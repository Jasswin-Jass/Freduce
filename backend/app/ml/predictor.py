"""Runtime ML predictor loaded once during FastAPI lifespan startup.

Provides fast (<10ms) two-stage inference with quantile p85 safety margins and
human-readable factor explanations. Safely falls back to the heuristic model if
artifacts are missing or insufficient responses exist.
"""

from __future__ import annotations

import json
import math
from pathlib import Path
from typing import Any
import joblib
import numpy as np

from app.ml.features import build_single_attendance_row, build_single_dish_row
from app.ml.train import ARTIFACTS_DIR, train_and_benchmark


class FReducePredictor:
    def __init__(self, artifacts_dir: Path | None = None) -> None:
        self.artifacts_dir = artifacts_dir or ARTIFACTS_DIR
        self.bundle: dict[str, Any] | None = None
        self.metadata: dict[str, Any] = {}

    @property
    def is_loaded(self) -> bool:
        return self.bundle is not None

    def load(self, auto_train_if_missing: bool = False) -> bool:
        bundle_path = self.artifacts_dir / "freduce_champion.joblib"
        metrics_path = self.artifacts_dir / "freduce_metrics.json"
        if not bundle_path.exists():
            if auto_train_if_missing:
                self.metadata = train_and_benchmark(artifacts_dir=self.artifacts_dir)
                self.bundle = joblib.load(bundle_path)
                return True
            return False
        self.bundle = joblib.load(bundle_path)
        if metrics_path.exists():
            self.metadata = json.loads(metrics_path.read_text(encoding="utf-8"))
        else:
            self.metadata = self.bundle.get("metadata", {})
        return True

    def get_priors(self) -> dict[str, Any]:
        return self.metadata.get("priors", {})

    def predict_attendance(
        self,
        *,
        meal_type: str,
        dow: int,
        month: int,
        is_weekend: bool,
        is_holiday: bool,
        is_pre_holiday: bool,
        is_post_holiday: bool,
        is_exam_period: bool,
        is_special_day: bool,
        is_special_menu: bool,
        is_monsoon_season: bool,
        total_enrolled_students: int,
        declared_response_count: int,
        declared_yes_students: int,
        rolling_7_meal_att_rate: float | None = None,
        rolling_28_meal_dow_att_rate: float | None = None,
        rolling_14_no_show_rate: float | None = None,
    ) -> tuple[float, float, str, list[str]]:
        """Returns (expected_attendance, p85_upper, mode, explanation_factors)."""
        factors: list[str] = []
        if is_holiday:
            factors.append("Holiday / semester break (lower hostel occupancy)")
        elif is_pre_holiday:
            factors.append("Day before holiday (early homeward exodus expected)")
        if is_weekend:
            factors.append("Weekend pattern (students travelling home)")
        if is_exam_period:
            factors.append("Exam period (higher mess consistency)")
        if is_special_menu:
            factors.append("Special menu day (higher student turnout)")
        if is_monsoon_season:
            factors.append("TN monsoon season (fewer students dining out)")

        priors = self.get_priors()
        r7 = (
            rolling_7_meal_att_rate
            if rolling_7_meal_att_rate is not None
            else priors.get("meal_att_rate", {}).get(meal_type.lower(), 0.80)
        )
        r28 = (
            rolling_28_meal_dow_att_rate
            if rolling_28_meal_dow_att_rate is not None
            else priors.get("meal_dow_att_rate", {}).get(f"{meal_type.lower()}_{dow}", r7)
        )
        r_ns = (
            rolling_14_no_show_rate
            if rolling_14_no_show_rate is not None
            else self.metadata.get("train_no_show_rate", 0.08)
        )

        # Fallback heuristic when ML bundle isn't loaded or no responses yet
        if not self.is_loaded or self.bundle is None:
            base = declared_yes_students if declared_yes_students > 0 else total_enrolled_students * r28
            expected = float(np.clip(base * (1.0 - r_ns), 0.0, total_enrolled_students))
            p85 = float(np.clip(expected * 1.07, expected, total_enrolled_students))
            factors.append(f"Heuristic fallback using {r_ns * 100:.1f}% no-show rate")
            return expected, p85, "heuristic", factors

        X = build_single_attendance_row(
            meal_type=meal_type,
            dow=dow,
            month=month,
            is_weekend=is_weekend,
            is_holiday=is_holiday,
            is_pre_holiday=is_pre_holiday,
            is_post_holiday=is_post_holiday,
            is_exam_period=is_exam_period,
            is_special_day=is_special_day,
            is_special_menu=is_special_menu,
            is_monsoon_season=is_monsoon_season,
            total_enrolled_students=total_enrolled_students,
            declared_response_count=declared_response_count,
            declared_yes_students=declared_yes_students,
            rolling_7_meal_att_rate=r7,
            rolling_28_meal_dow_att_rate=r28,
            rolling_14_no_show_rate=r_ns,
        )

        p50 = float(self.bundle["attendance_model"].predict(X)[0])
        p85 = float(self.bundle["attendance_p85_model"].predict(X)[0])
        p50 = float(np.clip(p50, 0.0, float(total_enrolled_students)))
        p85 = float(np.clip(max(p85, p50), p50, float(total_enrolled_students)))

        if declared_yes_students > 0:
            factors.append(
                f"Calibrated against {declared_yes_students} declared opt-ins "
                f"(historical no-show ~{r_ns * 100:.1f}%)"
            )
        else:
            factors.append(
                f"No student responses yet — anchored on historical {meal_type} rate ({r28 * 100:.0f}%)"
            )

        return p50, p85, "ml", factors

    def predict_dish(
        self,
        *,
        dish_name: str,
        category: str,
        portion_grams: int,
        is_veg: bool,
        meal_type: str,
        dow: int,
        is_weekend: bool,
        is_holiday: bool,
        is_pre_holiday: bool,
        is_exam_period: bool,
        is_special_menu: bool,
        is_monsoon_season: bool,
        expected_attendance: float,
        declared_yes_students: int,
        dish_declared_want_count: int,
        safety_blend: float = 0.35,
        hist_dish_take_rate: float | None = None,
        hist_dish_waste_rate: float | None = None,
    ) -> dict[str, Any]:
        priors = self.get_priors()
        take_rate = (
            hist_dish_take_rate
            if hist_dish_take_rate is not None
            else priors.get("dish_take_rate", {}).get(dish_name, 0.80)
        )
        waste_rate = (
            hist_dish_waste_rate
            if hist_dish_waste_rate is not None
            else priors.get("dish_waste_rate", {}).get(dish_name, 0.10)
        )
        no_show = self.metadata.get("train_no_show_rate", 0.08)

        factors: list[str] = [f"Historical take-rate for {dish_name}: {take_rate * 100:.0f}%"]
        if waste_rate >= 0.17:
            factors.append(f"High-leftover dish ({waste_rate * 100:.0f}% avg waste) — trimmed excess")
        elif waste_rate <= 0.07:
            factors.append(f"Popular low-waste dish ({waste_rate * 100:.0f}% avg waste)")

        if not self.is_loaded or self.bundle is None:
            base = (
                dish_declared_want_count * (1.0 - no_show)
                if dish_declared_want_count > 0
                else expected_attendance * take_rate
            )
            p50 = max(0.0, float(base))
            p85 = p50 * 1.08
            rec = int(math.ceil(p50 + safety_blend * max(0.0, p85 - p50)))
            return {
                "expected_demand": round(p50, 2),
                "p85_upper_demand": round(p85, 2),
                "safety_margin_portions": max(0, rec - int(math.ceil(p50))),
                "recommended_portions": rec,
                "recommended_grams": round(rec * float(portion_grams), 1),
                "prediction_mode": "heuristic",
                "model_version": "heuristic-v1",
                "confidence_score": 0.58,
                "historical_no_show_rate": round(no_show, 4),
                "historical_take_rate": round(take_rate, 4),
                "historical_waste_rate": round(waste_rate, 4),
                "explanation_factors": factors,
            }

        X = build_single_dish_row(
            meal_type=meal_type,
            category=category,
            portion_grams=portion_grams,
            is_veg=is_veg,
            dow=dow,
            is_weekend=is_weekend,
            is_holiday=is_holiday,
            is_pre_holiday=is_pre_holiday,
            is_exam_period=is_exam_period,
            is_special_menu=is_special_menu,
            is_monsoon_season=is_monsoon_season,
            expected_attendance=expected_attendance,
            declared_yes_students=declared_yes_students,
            dish_declared_want_count=dish_declared_want_count,
            hist_dish_take_rate=take_rate,
            hist_dish_waste_rate=waste_rate,
        )

        p50 = float(max(0.0, self.bundle["dish_model"].predict(X)[0]))
        p85 = float(max(p50, self.bundle["dish_p85_model"].predict(X)[0]))
        blended = p50 + safety_blend * (p85 - p50)
        rec = int(math.ceil(blended))
        margin = max(0, rec - int(math.ceil(p50)))

        # Confidence scales up with response participation and model R2
        model_r2 = float(self.metadata.get("dish_r2", 0.85))
        resp_signal = 1.0 if dish_declared_want_count > 0 else 0.78
        conf = float(np.clip(model_r2 * resp_signal, 0.50, 0.97))

        if dish_declared_want_count > 0:
            factors.append(
                f"Uses {dish_declared_want_count} declared WANT responses + p85 margin (+{margin})"
            )
        else:
            factors.append(f"Forecast from expected attendance ({expected_attendance:.0f}) × take-rate")

        return {
            "expected_demand": round(p50, 2),
            "p85_upper_demand": round(p85, 2),
            "safety_margin_portions": margin,
            "recommended_portions": rec,
            "recommended_grams": round(rec * float(portion_grams), 1),
            "prediction_mode": "ml",
            "model_version": self.metadata.get("champion_version", "freduce-ml"),
            "confidence_score": round(conf, 3),
            "historical_no_show_rate": round(no_show, 4),
            "historical_take_rate": round(take_rate, 4),
            "historical_waste_rate": round(waste_rate, 4),
            "explanation_factors": factors,
        }


predictor = FReducePredictor()
