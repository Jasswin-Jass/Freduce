"""Shared feature engineering for BOTH training and online FastAPI inference.

Keeping a single source of truth eliminates train/serve skew.
All rolling lag features strictly use past observations only (shift(1)).
"""

from __future__ import annotations

import numpy as np
import pandas as pd

MEAL_TYPE_MAP = {"breakfast": 0, "lunch": 1, "dinner": 2}
CATEGORY_MAP = {
    "staple": 0,
    "curry": 1,
    "side": 2,
    "breakfast_main": 3,
    "special": 4,
    "dessert": 5,
    "beverage": 6,
}

ATTENDANCE_FEATURES: list[str] = [
    "meal_type_code",
    "dow",
    "dow_sin",
    "dow_cos",
    "month_sin",
    "month_cos",
    "is_weekend",
    "is_holiday",
    "is_pre_holiday",
    "is_post_holiday",
    "is_exam_period",
    "is_special_day",
    "is_special_menu",
    "is_monsoon_season",
    "total_enrolled_students",
    "declared_response_count",
    "declared_yes_students",
    "declared_yes_ratio",
    "response_rate",
    "rolling_7_meal_att_rate",
    "rolling_28_meal_dow_att_rate",
    "rolling_14_no_show_rate",
]

DISH_FEATURES: list[str] = [
    "meal_type_code",
    "category_code",
    "portion_grams",
    "is_veg",
    "dow",
    "is_weekend",
    "is_holiday",
    "is_pre_holiday",
    "is_exam_period",
    "is_special_menu",
    "is_monsoon_season",
    "expected_attendance",
    "dish_declared_want_count",
    "dish_want_to_declared_ratio",
    "dish_want_to_expected_att_ratio",
    "hist_dish_take_rate",
    "hist_dish_waste_rate",
]


def add_attendance_features(df: pd.DataFrame) -> pd.DataFrame:
    """Compute leak-free chronological rolling features & cyclical encodings."""
    out = df.copy()
    out["meal_date_dt"] = pd.to_datetime(out["meal_date"])
    out = out.sort_values(["meal_date_dt", "meal_type"]).reset_index(drop=True)

    out["meal_type_code"] = out["meal_type"].map(MEAL_TYPE_MAP).fillna(1).astype(int)
    out["dow_sin"] = np.sin(2.0 * np.pi * out["dow"] / 7.0)
    out["dow_cos"] = np.cos(2.0 * np.pi * out["dow"] / 7.0)
    out["month_sin"] = np.sin(2.0 * np.pi * out["month"] / 12.0)
    out["month_cos"] = np.cos(2.0 * np.pi * out["month"] / 12.0)

    out["att_rate"] = out["actual_attendance"] / out["total_enrolled_students"].clip(lower=1)

    # Strictly shifted past rolling averages per meal_type
    out["rolling_7_meal_att_rate"] = (
        out.groupby("meal_type")["att_rate"]
        .transform(lambda s: s.shift(1).rolling(7, min_periods=1).mean())
        .fillna(0.80)
    )
    out["rolling_28_meal_dow_att_rate"] = (
        out.groupby(["meal_type", "dow"])["att_rate"]
        .transform(lambda s: s.shift(1).rolling(4, min_periods=1).mean())
        .fillna(out["rolling_7_meal_att_rate"])
    )
    out["rolling_14_no_show_rate"] = (
        out.groupby("meal_type")["no_show_rate"]
        .transform(lambda s: s.shift(1).rolling(14, min_periods=1).mean())
        .fillna(0.08)
    )
    return out


def add_dish_features(
    dishes_df: pd.DataFrame,
    predicted_attendance_series: pd.Series | None = None,
) -> pd.DataFrame:
    """Compute leak-free dish-level rolling take-rate and leftover-rate features."""
    out = dishes_df.copy()
    out["meal_date_dt"] = pd.to_datetime(out["meal_date"])
    out = out.sort_values(["meal_date_dt", "meal_type", "dish_name"]).reset_index(drop=True)

    out["meal_type_code"] = out["meal_type"].map(MEAL_TYPE_MAP).fillna(1).astype(int)
    out["category_code"] = out["category"].map(CATEGORY_MAP).fillna(1).astype(int)

    if predicted_attendance_series is not None:
        out["expected_attendance"] = predicted_attendance_series.values
    else:
        out["expected_attendance"] = out["actual_attendance"]

    out["dish_want_to_declared_ratio"] = out["dish_declared_want_count"] / out[
        "declared_yes_students"
    ].clip(lower=1)
    out["dish_want_to_expected_att_ratio"] = out["dish_declared_want_count"] / out[
        "expected_attendance"
    ].clip(lower=1)

    out["hist_dish_take_rate"] = (
        out.groupby("dish_name")["take_rate"]
        .transform(lambda s: s.shift(1).rolling(10, min_periods=1).mean())
        .fillna(0.80)
    )
    out["hist_dish_waste_rate"] = (
        out.groupby("dish_name")["waste_rate"]
        .transform(lambda s: s.shift(1).rolling(10, min_periods=1).mean())
        .fillna(0.10)
    )
    return out


def build_single_attendance_row(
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
    rolling_7_meal_att_rate: float,
    rolling_28_meal_dow_att_rate: float,
    rolling_14_no_show_rate: float,
) -> pd.DataFrame:
    enrolled = max(total_enrolled_students, 1)
    resp_count = max(declared_response_count, 0)
    yes_ratio = declared_yes_students / max(resp_count, 1)
    response_rate = resp_count / enrolled
    return pd.DataFrame(
        [
            {
                "meal_type_code": MEAL_TYPE_MAP.get(meal_type.lower(), 1),
                "dow": dow,
                "dow_sin": float(np.sin(2.0 * np.pi * dow / 7.0)),
                "dow_cos": float(np.cos(2.0 * np.pi * dow / 7.0)),
                "month_sin": float(np.sin(2.0 * np.pi * month / 12.0)),
                "month_cos": float(np.cos(2.0 * np.pi * month / 12.0)),
                "is_weekend": int(is_weekend),
                "is_holiday": int(is_holiday),
                "is_pre_holiday": int(is_pre_holiday),
                "is_post_holiday": int(is_post_holiday),
                "is_exam_period": int(is_exam_period),
                "is_special_day": int(is_special_day),
                "is_special_menu": int(is_special_menu),
                "is_monsoon_season": int(is_monsoon_season),
                "total_enrolled_students": enrolled,
                "declared_response_count": resp_count,
                "declared_yes_students": declared_yes_students,
                "declared_yes_ratio": float(np.clip(yes_ratio, 0.0, 1.0)),
                "response_rate": float(np.clip(response_rate, 0.0, 1.0)),
                "rolling_7_meal_att_rate": float(np.clip(rolling_7_meal_att_rate, 0.1, 1.0)),
                "rolling_28_meal_dow_att_rate": float(
                    np.clip(rolling_28_meal_dow_att_rate, 0.1, 1.0)
                ),
                "rolling_14_no_show_rate": float(np.clip(rolling_14_no_show_rate, 0.0, 0.5)),
            }
        ]
    )[ATTENDANCE_FEATURES]


def build_single_dish_row(
    *,
    meal_type: str,
    category: str,
    portion_grams: int,
    is_veg: bool,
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
    hist_dish_take_rate: float,
    hist_dish_waste_rate: float,
) -> pd.DataFrame:
    return pd.DataFrame(
        [
            {
                "meal_type_code": MEAL_TYPE_MAP.get(meal_type.lower(), 1),
                "category_code": CATEGORY_MAP.get(category.lower(), 1),
                "portion_grams": int(portion_grams),
                "is_veg": int(is_veg),
                "dow": dow,
                "is_weekend": int(is_weekend),
                "is_holiday": int(is_holiday),
                "is_pre_holiday": int(is_pre_holiday),
                "is_exam_period": int(is_exam_period),
                "is_special_menu": int(is_special_menu),
                "is_monsoon_season": int(is_monsoon_season),
                "expected_attendance": float(max(expected_attendance, 1.0)),
                "dish_declared_want_count": int(max(dish_declared_want_count, 0)),
                "dish_want_to_declared_ratio": float(
                    dish_declared_want_count / max(declared_yes_students, 1)
                ),
                "dish_want_to_expected_att_ratio": float(
                    dish_declared_want_count / max(expected_attendance, 1.0)
                ),
                "hist_dish_take_rate": float(np.clip(hist_dish_take_rate, 0.2, 1.0)),
                "hist_dish_waste_rate": float(np.clip(hist_dish_waste_rate, 0.0, 0.6)),
            }
        ]
    )[DISH_FEATURES]
