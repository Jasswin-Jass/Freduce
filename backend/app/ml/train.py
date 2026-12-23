"""Two-stage ML training & benchmarking pipeline for FReduce.

Compares:
  1. Existing Heuristic Baseline (declared_yes * (1 - train_no_show_rate))
  2. Ridge Regression (regularized linear model, strong for small-N cold starts)
  3. Random Forest Regressor
  4. HistGradientBoostingRegressor (p50 + p85 quantile model for safety margins)

Uses STRICT chronological (80% / 20%) train/holdout split to prevent data leakage.
Persists champion bundle + metadata JSON under `backend/app/ml/artifacts/`.
"""

from __future__ import annotations

import json
from datetime import datetime, timezone
from pathlib import Path
from typing import Any
import joblib
import numpy as np
import pandas as pd
from sklearn.ensemble import HistGradientBoostingRegressor, RandomForestRegressor
from sklearn.inspection import permutation_importance
from sklearn.linear_model import Ridge
from sklearn.metrics import mean_absolute_error, r2_score, root_mean_squared_error
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import StandardScaler

from app.ml.data_generator import save_synthetic_datasets
from app.ml.features import (
    ATTENDANCE_FEATURES,
    DISH_FEATURES,
    add_attendance_features,
    add_dish_features,
)

ARTIFACTS_DIR = Path(__file__).resolve().parent / "artifacts"
MODEL_BUNDLE_PATH = ARTIFACTS_DIR / "freduce_champion.joblib"
METRICS_JSON_PATH = ARTIFACTS_DIR / "freduce_metrics.json"


def _compute_metrics(y_true: np.ndarray, y_pred: np.ndarray) -> dict[str, float]:
    y_pred_clean = np.maximum(0.0, y_pred)
    mae = float(mean_absolute_error(y_true, y_pred_clean))
    rmse = float(root_mean_squared_error(y_true, y_pred_clean))
    denom = np.maximum(np.abs(y_true), 1.0)
    mape = float(np.mean(np.abs(y_true - y_pred_clean) / denom) * 100.0)
    r2 = float(r2_score(y_true, y_pred_clean))
    return {
        "mae": round(mae, 2),
        "rmse": round(rmse, 2),
        "mape": round(mape, 2),
        "r2": round(r2, 4),
    }


def _normalized_importance(
    model: Any,
    X_val: pd.DataFrame,
    y_val: np.ndarray,
    feature_names: list[str],
) -> dict[str, float]:
    try:
        perm = permutation_importance(
            model, X_val, y_val, n_repeats=5, random_state=42, scoring="neg_mean_absolute_error"
        )
        raw = np.maximum(0.0, perm.importances_mean)
        total = float(raw.sum())
        if total <= 0:
            return {f: round(1.0 / len(feature_names), 4) for f in feature_names}
        pairs = sorted(
            [(f, float(v / total)) for f, v in zip(feature_names, raw)],
            key=lambda kv: kv[1],
            reverse=True,
        )
        return {k: round(v, 4) for k, v in pairs[:10]}
    except Exception:
        return {}


def train_and_benchmark(
    *,
    meals_df: pd.DataFrame | None = None,
    dishes_df: pd.DataFrame | None = None,
    dataset_source: str = "synthetic_tamil_nadu",
    artifacts_dir: Path | None = None,
) -> dict[str, Any]:
    target_dir = artifacts_dir or ARTIFACTS_DIR
    target_dir.mkdir(parents=True, exist_ok=True)

    if meals_df is None or dishes_df is None:
        m_path, d_path = save_synthetic_datasets(target_dir)
        meals_df = pd.read_csv(m_path)
        dishes_df = pd.read_csv(d_path)

    # --- Feature engineering (chronological, leak-free) ---
    meals_feat = add_attendance_features(meals_df)
    split_meal_date = meals_feat["meal_date_dt"].quantile(0.80)
    m_train = meals_feat[meals_feat["meal_date_dt"] <= split_meal_date].copy()
    m_val = meals_feat[meals_feat["meal_date_dt"] > split_meal_date].copy()

    X_m_train = m_train[ATTENDANCE_FEATURES]
    y_m_train = m_train["actual_attendance"].values.astype(float)
    X_m_val = m_val[ATTENDANCE_FEATURES]
    y_m_val = m_val["actual_attendance"].values.astype(float)

    train_no_show_rate = float(m_train["no_show_rate"].mean())

    # --- Stage 1: Attendance Benchmarking ---
    att_candidates: dict[str, Any] = {
        "Ridge": Pipeline(
            [("scaler", StandardScaler()), ("model", Ridge(alpha=5.0))]
        ),
        "RandomForest": RandomForestRegressor(
            n_estimators=180, max_depth=10, min_samples_leaf=3, random_state=42, n_jobs=-1
        ),
        "HistGradientBoosting": HistGradientBoostingRegressor(
            loss="squared_error",
            max_depth=6,
            learning_rate=0.06,
            max_iter=220,
            min_samples_leaf=10,
            l2_regularization=1.0,
            random_state=42,
        ),
    }

    baseline_att_pred = m_val["declared_yes_students"].values * (1.0 - train_no_show_rate)
    att_results: dict[str, dict[str, float]] = {
        "HeuristicBaseline": _compute_metrics(y_m_val, baseline_att_pred)
    }
    fitted_att_models: dict[str, Any] = {}

    for name, est in att_candidates.items():
        est.fit(X_m_train, y_m_train)
        preds = est.predict(X_m_val)
        att_results[name] = _compute_metrics(y_m_val, preds)
        fitted_att_models[name] = est

    best_att_name = min(fitted_att_models, key=lambda n: att_results[n]["mae"])
    best_att_model = fitted_att_models[best_att_name]

    # Quantile p85 upper-bound attendance model for calibrated safety margins
    att_p85_model = HistGradientBoostingRegressor(
        loss="quantile",
        quantile=0.85,
        max_depth=6,
        learning_rate=0.06,
        max_iter=220,
        min_samples_leaf=10,
        random_state=42,
    )
    att_p85_model.fit(X_m_train, y_m_train)

    # --- Stage 2: Dish-Level Consumption Benchmarking ---
    # Use out-of-sample / stage-1 attendance on holdout, actual attendance in training
    val_att_pred_map = dict(
        zip(m_val["meal_id"].values, np.maximum(1.0, best_att_model.predict(X_m_val)))
    )
    dishes_feat = add_dish_features(dishes_df)
    dishes_feat["expected_attendance"] = dishes_feat.apply(
        lambda r: val_att_pred_map.get(r["meal_id"], r["actual_attendance"]), axis=1
    )
    # Recompute ratio using stage-1 attendance on validation rows
    dishes_feat["dish_want_to_expected_att_ratio"] = dishes_feat[
        "dish_declared_want_count"
    ] / dishes_feat["expected_attendance"].clip(lower=1.0)

    d_train = dishes_feat[dishes_feat["meal_date_dt"] <= split_meal_date].copy()
    d_val = dishes_feat[dishes_feat["meal_date_dt"] > split_meal_date].copy()

    X_d_train = d_train[DISH_FEATURES]
    y_d_train = d_train["actual_portions_consumed"].values.astype(float)
    X_d_val = d_val[DISH_FEATURES]
    y_d_val = d_val["actual_portions_consumed"].values.astype(float)

    baseline_dish_pred = d_val["dish_declared_want_count"].values * (1.0 - train_no_show_rate)
    dish_results: dict[str, dict[str, float]] = {
        "HeuristicBaseline": _compute_metrics(y_d_val, baseline_dish_pred)
    }

    dish_candidates: dict[str, Any] = {
        "Ridge": Pipeline(
            [("scaler", StandardScaler()), ("model", Ridge(alpha=5.0))]
        ),
        "RandomForest": RandomForestRegressor(
            n_estimators=180, max_depth=12, min_samples_leaf=3, random_state=42, n_jobs=-1
        ),
        "HistGradientBoosting": HistGradientBoostingRegressor(
            loss="squared_error",
            max_depth=6,
            learning_rate=0.06,
            max_iter=240,
            min_samples_leaf=12,
            l2_regularization=1.0,
            random_state=42,
        ),
    }

    fitted_dish_models: dict[str, Any] = {}
    for name, est in dish_candidates.items():
        est.fit(X_d_train, y_d_train)
        preds = est.predict(X_d_val)
        dish_results[name] = _compute_metrics(y_d_val, preds)
        fitted_dish_models[name] = est

    best_dish_name = min(fitted_dish_models, key=lambda n: dish_results[n]["mae"])
    best_dish_model = fitted_dish_models[best_dish_name]

    # Quantile p85 upper-bound dish model for dynamic safety buffer
    dish_p85_model = HistGradientBoostingRegressor(
        loss="quantile",
        quantile=0.85,
        max_depth=6,
        learning_rate=0.06,
        max_iter=240,
        min_samples_leaf=12,
        random_state=42,
    )
    dish_p85_model.fit(X_d_train, y_d_train)

    # Prior lookup tables for cold-start inference defaults
    meal_att_rate_lookup = (
        m_train.groupby("meal_type")["att_rate"].mean().round(4).to_dict()
    )
    meal_dow_att_rate_lookup = {
        f"{mt}_{dow}": round(float(val), 4)
        for (mt, dow), val in m_train.groupby(["meal_type", "dow"])["att_rate"].mean().items()
    }
    dish_take_rate_lookup = (
        d_train.groupby("dish_name")["take_rate"].mean().round(4).to_dict()
    )
    dish_waste_rate_lookup = (
        d_train.groupby("dish_name")["waste_rate"].mean().round(4).to_dict()
    )

    att_importances = _normalized_importance(
        best_att_model, X_m_val, y_m_val, ATTENDANCE_FEATURES
    )
    dish_importances = _normalized_importance(
        best_dish_model, X_d_val, y_d_val, DISH_FEATURES
    )

    trained_at = datetime.now(timezone.utc).isoformat()
    version = f"freduce-ml-{datetime.now(timezone.utc).strftime('%Y%m%d%H%M%S')}"

    benchmarks = []
    for name in ["HeuristicBaseline", "Ridge", "RandomForest", "HistGradientBoosting"]:
        a = att_results[name]
        d = dish_results[name]
        benchmarks.append(
            {
                "model_name": name,
                "attendance_mae": a["mae"],
                "attendance_rmse": a["rmse"],
                "attendance_mape": a["mape"],
                "attendance_r2": a["r2"],
                "dish_mae": d["mae"],
                "dish_rmse": d["rmse"],
                "dish_mape": d["mape"],
                "dish_r2": d["r2"],
            }
        )

    best_att = att_results[best_att_name]
    best_dish = dish_results[best_dish_name]
    base_att_mae = att_results["HeuristicBaseline"]["mae"]
    base_dish_mae = dish_results["HeuristicBaseline"]["mae"]
    att_imp_pct = (
        round((base_att_mae - best_att["mae"]) / base_att_mae * 100.0, 2)
        if base_att_mae > 0
        else 0.0
    )
    dish_imp_pct = (
        round((base_dish_mae - best_dish["mae"]) / base_dish_mae * 100.0, 2)
        if base_dish_mae > 0
        else 0.0
    )

    metadata: dict[str, Any] = {
        "champion_version": version,
        "model_type": f"Att:{best_att_name} + Dish:{best_dish_name} + QuantileP85",
        "attendance_model_name": best_att_name,
        "dish_model_name": best_dish_name,
        "dataset_source": dataset_source,
        "training_rows_meals": int(len(m_train)),
        "training_rows_dishes": int(len(d_train)),
        "holdout_rows_meals": int(len(m_val)),
        "holdout_rows_dishes": int(len(d_val)),
        "attendance_mae": best_att["mae"],
        "attendance_rmse": best_att["rmse"],
        "attendance_mape": best_att["mape"],
        "attendance_r2": best_att["r2"],
        "dish_mae": best_dish["mae"],
        "dish_rmse": best_dish["rmse"],
        "dish_mape": best_dish["mape"],
        "dish_r2": best_dish["r2"],
        "baseline_attendance_mae": base_att_mae,
        "baseline_dish_mae": dish_results["HeuristicBaseline"]["mae"],
        "attendance_mae_improvement_pct": att_imp_pct,
        "dish_mae_improvement_pct": dish_imp_pct,
        "trained_at": trained_at,
        "train_no_show_rate": round(train_no_show_rate, 4),
        "benchmarks": benchmarks,
        "attendance_feature_importances": att_importances,
        "dish_feature_importances": dish_importances,
        "priors": {
            "meal_att_rate": meal_att_rate_lookup,
            "meal_dow_att_rate": meal_dow_att_rate_lookup,
            "dish_take_rate": dish_take_rate_lookup,
            "dish_waste_rate": dish_waste_rate_lookup,
        },
    }

    bundle = {
        "version": version,
        "attendance_model": best_att_model,
        "attendance_p85_model": att_p85_model,
        "dish_model": best_dish_model,
        "dish_p85_model": dish_p85_model,
        "metadata": metadata,
    }

    bundle_path = target_dir / "freduce_champion.joblib"
    metrics_path = target_dir / "freduce_metrics.json"
    joblib.dump(bundle, bundle_path)
    metrics_path.write_text(json.dumps(metadata, indent=2), encoding="utf-8")

    return metadata


if __name__ == "__main__":
    summary = train_and_benchmark()
    print(f"Champion: {summary['champion_version']} ({summary['model_type']})")
    print(
        f"Attendance MAE: {summary['attendance_mae']} vs Baseline {summary['baseline_attendance_mae']} "
        f"({summary['attendance_mae_improvement_pct']}% better) | R2={summary['attendance_r2']}"
    )
    print(
        f"Dish MAE: {summary['dish_mae']} vs Baseline {summary['baseline_dish_mae']} "
        f"({summary['dish_mae_improvement_pct']}% better) | R2={summary['dish_r2']}"
    )
    print("\nBenchmarks:")
    for row in summary["benchmarks"]:
        print(
            f"  {row['model_name']:22s} | Att MAE={row['attendance_mae']:5.2f} R2={row['attendance_r2']:.4f} "
            f"| Dish MAE={row['dish_mae']:5.2f} R2={row['dish_r2']:.4f}"
        )
