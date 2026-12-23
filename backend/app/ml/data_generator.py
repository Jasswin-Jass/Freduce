"""Authentic Tamil Nadu college hostel synthetic dataset generator.

Generates 1 full academic year (~365 days x 3 meals = 1,095 meals) and ~4,400+
dish-level consumption & waste rows modelled on an 800-student Tamil Nadu
engineering/arts hostel (context aligned with TNAU / CIT institutional examples
in the FReduce presentation).

Clearly flagged as synthetic bootstrap data (`dataset_source="synthetic_tamil_nadu"`)
so admins can transparently see when predictions come from bootstrap data vs
production barcode & waste logs.
"""

from __future__ import annotations

from dataclasses import dataclass
from datetime import date, timedelta
from pathlib import Path
import numpy as np
import pandas as pd


@dataclass(frozen=True)
class DishProfile:
    name: str
    category: str  # staple, curry, side, breakfast_main, dessert, special, beverage
    default_portion_grams: int
    base_take_rate: float  # fraction of attendees who eat it
    waste_tendency: float  # typical leftover fraction relative to prepared
    declared_opt_in_rate: float  # fraction of respondents marking WANT
    avg_cost_per_kg_inr: float
    water_liters_per_kg: float
    co2_kg_per_kg: float
    is_veg: bool = True


# Authentic Tamil Nadu hostel dishes with realistic portion sizes, popularity & sustainability impact
TN_DISHES: list[DishProfile] = [
    # Breakfast mains & accompaniments
    DishProfile("Idli", "breakfast_main", 180, 0.90, 0.05, 0.91, 65, 1100, 1.1),
    DishProfile("Dosa", "breakfast_main", 170, 0.94, 0.04, 0.95, 78, 1200, 1.2),
    DishProfile("Ven Pongal", "breakfast_main", 210, 0.80, 0.11, 0.82, 85, 1650, 1.5),
    DishProfile("Poori", "breakfast_main", 160, 0.92, 0.06, 0.94, 92, 1450, 1.4),
    DishProfile("Upma", "breakfast_main", 190, 0.56, 0.24, 0.59, 60, 1150, 1.0),
    DishProfile("Rava Kichadi", "breakfast_main", 190, 0.62, 0.20, 0.66, 70, 1300, 1.1),
    DishProfile("Medu Vadai", "side", 60, 0.84, 0.06, 0.85, 145, 1900, 1.6),
    DishProfile("Coconut Chutney", "side", 50, 0.88, 0.09, 0.84, 110, 1500, 1.2),
    DishProfile("Potato Masala", "curry", 110, 0.86, 0.08, 0.85, 88, 900, 0.9),
    # Lunch staples, kuzhambu, sides, specials
    DishProfile("Rice", "staple", 240, 0.95, 0.07, 0.94, 58, 2500, 2.7),
    DishProfile("Sambar", "curry", 150, 0.91, 0.09, 0.89, 75, 1350, 1.2),
    DishProfile("Rasam", "curry", 110, 0.78, 0.14, 0.74, 48, 850, 0.7),
    DishProfile("Vegetable Curry", "curry", 110, 0.71, 0.17, 0.73, 95, 950, 0.9),
    DishProfile("Poriyal", "side", 85, 0.67, 0.19, 0.68, 92, 780, 0.8),
    DishProfile("Kootu", "side", 95, 0.64, 0.21, 0.65, 88, 1150, 1.0),
    DishProfile("Curd", "side", 100, 0.84, 0.10, 0.82, 72, 1020, 1.8),
    DishProfile("Mor Kuzhambu", "curry", 120, 0.74, 0.15, 0.72, 82, 1200, 1.4),
    DishProfile("Kara Kuzhambu", "curry", 120, 0.76, 0.14, 0.75, 96, 1300, 1.3),
    DishProfile("Lemon Rice", "staple", 220, 0.81, 0.11, 0.82, 74, 2100, 2.2),
    DishProfile("Curd Rice", "staple", 220, 0.85, 0.08, 0.84, 70, 1950, 2.4),
    DishProfile("Veg Biryani", "special", 280, 0.94, 0.05, 0.96, 145, 2400, 2.6),
    DishProfile("Chicken Biryani", "special", 300, 0.97, 0.04, 0.98, 250, 3800, 5.2, is_veg=False),
    DishProfile("Bitter Gourd Poriyal", "side", 80, 0.43, 0.30, 0.46, 98, 700, 0.7),
    # Dinner items
    DishProfile("Chapathi", "staple", 170, 0.88, 0.07, 0.89, 72, 1500, 1.1),
    DishProfile("Parotta", "special", 190, 0.96, 0.04, 0.97, 105, 1600, 1.3),
    DishProfile("Veg Kurma", "curry", 140, 0.86, 0.08, 0.86, 110, 1350, 1.3),
    DishProfile("Salna", "curry", 130, 0.90, 0.07, 0.89, 115, 1400, 1.4),
    DishProfile("Tomato Rice", "staple", 220, 0.79, 0.12, 0.79, 76, 2000, 2.1),
    DishProfile("Dal Tadka", "curry", 130, 0.77, 0.12, 0.76, 86, 1750, 1.2),
    DishProfile("Fried Rice", "special", 240, 0.91, 0.06, 0.93, 125, 2200, 2.4),
]

TN_DISH_BY_NAME: dict[str, DishProfile] = {d.name: d for d in TN_DISHES}


def build_tn_academic_calendar(year: int = 2026) -> dict[date, tuple[str, str]]:
    """Representative Tamil Nadu public/cultural holidays & semester exam calendar."""
    events: dict[date, tuple[str, str]] = {
        date(year, 1, 1): ("holiday", "New Year's Day"),
        date(year, 1, 14): ("holiday", "Bhogi / Pongal Eve"),
        date(year, 1, 15): ("holiday", "Thai Pongal"),
        date(year, 1, 16): ("holiday", "Mattu Pongal"),
        date(year, 1, 17): ("holiday", "Kaanum Pongal"),
        date(year, 1, 26): ("holiday", "Republic Day"),
        date(year, 2, 1): ("holiday", "Thai Poosam"),
        date(year, 3, 21): ("holiday", "Ramzan (Eid-ul-Fitr)"),
        date(year, 4, 3): ("holiday", "Good Friday"),
        date(year, 4, 14): ("holiday", "Tamil New Year (Puthandu)"),
        date(year, 5, 1): ("holiday", "May Day"),
        date(year, 6, 17): ("holiday", "Bakrid (Eid-ul-Adha)"),
        date(year, 8, 15): ("holiday", "Independence Day"),
        date(year, 9, 14): ("holiday", "Vinayagar Chaturthi"),
        date(year, 10, 2): ("holiday", "Gandhi Jayanti"),
        date(year, 10, 19): ("holiday", "Ayudha Pooja"),
        date(year, 10, 20): ("holiday", "Vijayadashami"),
        date(year, 11, 8): ("holiday", "Deepavali"),
        date(year, 11, 9): ("holiday", "Deepavali Holiday"),
        date(year, 12, 25): ("holiday", "Christmas"),
        date(year, 2, 14): ("special_day", "Hostel Cultural Fest"),
        date(year, 3, 7): ("special_day", "Annual Sports Day"),
        date(year, 9, 25): ("special_day", "College Technical Symposium"),
    }

    # Add realistic TN university semester exam windows (May & Nov/Dec)
    for d in range(11, 26):
        events.setdefault(date(year, 5, d), ("exam_period", "Even Semester Exams"))
    for d in range(23, 31):
        events.setdefault(date(year, 11, d), ("exam_period", "Odd Semester Exams"))
    for d in range(1, 13):
        events.setdefault(date(year, 12, d), ("exam_period", "Odd Semester Exams"))
    # Internal Assessment (CIA) weeks
    for d in range(9, 15):
        events.setdefault(date(year, 3, d), ("exam_period", "CIA-I Internal Exams"))
    for d in range(14, 20):
        events.setdefault(date(year, 9, d), ("exam_period", "CIA-II Internal Exams"))

    # Brief semester breaks
    for d in range(26, 32):
        events.setdefault(date(year, 5, d), ("semester_break", "Summer Vacation"))
    for d in range(1, 8):
        events.setdefault(date(year, 6, d), ("semester_break", "Summer Vacation"))

    return events


def _pick_menu_for_meal(
    rng: np.random.Generator,
    meal_date: date,
    meal_type: str,
    is_special_menu: bool,
) -> list[str]:
    dow = meal_date.weekday()  # 0=Mon .. 6=Sun
    if meal_type == "breakfast":
        rotation = [
            ["Idli", "Sambar", "Coconut Chutney", "Medu Vadai"],
            ["Dosa", "Sambar", "Coconut Chutney"],
            ["Ven Pongal", "Sambar", "Coconut Chutney", "Medu Vadai"],
            ["Upma", "Coconut Chutney", "Sambar"],
            ["Poori", "Potato Masala"],
            ["Rava Kichadi", "Coconut Chutney", "Medu Vadai"],
            ["Dosa", "Potato Masala", "Coconut Chutney"],
        ]
        return rotation[dow]

    if meal_type == "lunch":
        if is_special_menu or dow == 4:  # Friday special (matches FReduce slide!)
            if dow == 6:
                return ["Chicken Biryani", "Curd", "Sambar", "Vegetable Curry"]
            if dow == 4 and rng.random() < 0.35:
                return ["Veg Biryani", "Curd", "Vegetable Curry", "Rasam"]
            return ["Rice", "Sambar", "Vegetable Curry", "Curd"]
        if dow == 1:
            return ["Rice", "Sambar", "Bitter Gourd Poriyal", "Rasam", "Curd"]
        if dow == 2:
            return ["Rice", "Kara Kuzhambu", "Poriyal", "Rasam", "Curd"]
        if dow == 3:
            return ["Lemon Rice", "Mor Kuzhambu", "Kootu", "Curd"]
        if dow == 5:
            return ["Curd Rice", "Rice", "Sambar", "Poriyal"]
        return ["Rice", "Sambar", "Vegetable Curry", "Curd"]

    # Dinner
    if is_special_menu or dow == 6:
        return ["Parotta", "Salna", "Curd Rice"]
    rotation = [
        ["Chapathi", "Veg Kurma", "Curd Rice"],
        ["Idli", "Sambar", "Coconut Chutney"],
        ["Dosa", "Sambar", "Coconut Chutney"],
        ["Tomato Rice", "Dal Tadka", "Curd"],
        ["Chapathi", "Dal Tadka", "Curd Rice"],
        ["Fried Rice", "Veg Kurma", "Curd"],
        ["Parotta", "Salna", "Curd Rice"],
    ]
    return rotation[dow]


def generate_tn_synthetic_dataset(
    start_date: date = date(2026, 1, 1),
    num_days: int = 365,
    total_enrolled_students: int = 800,
    seed: int = 42,
) -> tuple[pd.DataFrame, pd.DataFrame]:
    """Generate (meals_df, dish_logs_df) with realistic Tamil Nadu hostel patterns."""
    rng = np.random.default_rng(seed)

    # Combine calendar events across years touched by the window
    calendar_events: dict[date, tuple[str, str]] = {}
    for yr in {start_date.year, (start_date + timedelta(days=num_days)).year}:
        calendar_events.update(build_tn_academic_calendar(yr))

    meal_rows: list[dict] = []
    dish_rows: list[dict] = []

    # Track rolling history by (meal_type, dow) for realistic day-to-day drift
    meal_hist_rates: dict[tuple[str, int], list[float]] = {}
    meal_type_order = ["breakfast", "lunch", "dinner"]
    meal_base_rate = {
        "breakfast": 0.77,
        "lunch": 0.84,
        "dinner": 0.81,
    }

    for day_idx in range(num_days):
        curr = start_date + timedelta(days=day_idx)
        next_day = curr + timedelta(days=1)
        prev_day = curr - timedelta(days=1)
        dow = curr.weekday()
        is_weekend = int(dow >= 5)

        ev = calendar_events.get(curr)
        ev_next = calendar_events.get(next_day)
        ev_prev = calendar_events.get(prev_day)

        is_holiday = int(ev is not None and ev[0] in ("holiday", "semester_break"))
        is_semester_break = int(ev is not None and ev[0] == "semester_break")
        is_exam_period = int(ev is not None and ev[0] == "exam_period")
        is_special_day = int(ev is not None and ev[0] == "special_day")
        is_pre_holiday = int(
            ev_next is not None and ev_next[0] in ("holiday", "semester_break") and not is_holiday
        )
        # Also Friday dinner before weekend often experiences early homeward travel
        is_friday_evening = int(dow == 4)
        is_post_holiday = int(
            ev_prev is not None and ev_prev[0] in ("holiday", "semester_break") and not is_holiday
        )

        # Tamil Nadu Northeast monsoon (Oct–Dec) keeps students inside hostel mess slightly more
        is_monsoon_season = int(curr.month in (10, 11, 12))
        rainy_day = int(is_monsoon_season and rng.random() < 0.35)

        for meal_type in meal_type_order:
            is_special_menu = int(
                (meal_type == "lunch" and dow == 6)
                or (meal_type == "dinner" and dow == 6)
                or (meal_type == "lunch" and dow == 4 and rng.random() < 0.4)
                or is_special_day
            )
            menu_dishes = _pick_menu_for_meal(rng, curr, meal_type, bool(is_special_menu))

            # Attendance rate simulation (capturing real TN hostel dynamics)
            rate = meal_base_rate[meal_type]
            if is_weekend:
                rate -= 0.14 if meal_type == "breakfast" else 0.11
            if is_friday_evening and meal_type == "dinner":
                rate -= 0.08
            if is_pre_holiday:
                rate -= 0.13 if meal_type == "breakfast" else 0.18
            if is_holiday:
                rate -= 0.34
            if is_semester_break:
                rate -= 0.12
            if is_post_holiday and meal_type == "breakfast":
                rate -= 0.09
            if is_exam_period and not is_holiday:
                rate += 0.05 if meal_type != "breakfast" else 0.02
            if is_special_menu and not is_holiday:
                rate += 0.11
            if rainy_day and not is_holiday:
                rate += 0.04
            if is_special_day:
                rate += 0.07

            # Unpopular main dishes slightly reduce turnout
            if any(d in ("Upma", "Rava Kichadi") for d in menu_dishes):
                rate -= 0.06

            # Subtle seasonal academic-term wave + realistic noise
            wave = 0.025 * np.sin(2.0 * np.pi * day_idx / 90.0)
            noise = rng.normal(0.0, 0.028)
            actual_rate = float(np.clip(rate + wave + noise, 0.18, 0.96))

            # Add slight Tuesday/Friday anchoring close to FReduce slide (800 -> ~674 Friday lunch!)
            if meal_type == "lunch" and dow == 4 and not is_holiday and not is_pre_holiday:
                actual_rate = float(np.clip(0.842 + rng.normal(0.0, 0.022), 0.72, 0.95))

            actual_attendance = int(round(total_enrolled_students * actual_rate))

            # Student app response behavior (declared vs actual gap!)
            response_participation = float(
                np.clip(0.86 - 0.05 * is_weekend - 0.08 * is_holiday + rng.normal(0, 0.03), 0.55, 0.96)
            )
            declared_response_count = int(round(total_enrolled_students * response_participation))

            # Realistic declared-yes bias: students slightly OVER-promise attendance on weekdays/pre-holidays
            no_show_rate = float(
                np.clip(
                    0.065
                    + 0.045 * is_weekend
                    + 0.075 * is_pre_holiday
                    + 0.04 * is_holiday
                    - 0.025 * is_special_menu
                    - 0.02 * is_exam_period
                    + rng.normal(0, 0.015),
                    0.02,
                    0.28,
                )
            )
            walk_in_rate = float(
                np.clip(
                    0.04 + 0.03 * is_special_menu + 0.02 * rainy_day + rng.normal(0, 0.01),
                    0.01,
                    0.15,
                )
            )
            # Declared YES such that actual ≈ declared_yes*(1-no_show) + walk_in
            declared_yes_raw = (actual_attendance - walk_in_rate * declared_response_count) / max(
                1.0 - no_show_rate, 0.5
            )
            declared_yes_students = int(
                np.clip(round(declared_yes_raw), int(actual_attendance * 0.65), declared_response_count)
            )
            declared_yes_ratio = declared_yes_students / max(declared_response_count, 1)

            # Update rolling history for inspection
            meal_hist_rates.setdefault((meal_type, dow), []).append(actual_attendance)

            meal_id = len(meal_rows) + 1
            meal_rows.append(
                {
                    "meal_id": meal_id,
                    "meal_date": curr.isoformat(),
                    "meal_type": meal_type,
                    "dow": dow,
                    "month": curr.month,
                    "is_weekend": is_weekend,
                    "is_holiday": is_holiday,
                    "is_pre_holiday": is_pre_holiday,
                    "is_post_holiday": is_post_holiday,
                    "is_exam_period": is_exam_period,
                    "is_special_day": is_special_day,
                    "is_special_menu": is_special_menu,
                    "is_monsoon_season": is_monsoon_season,
                    "total_enrolled_students": total_enrolled_students,
                    "declared_response_count": declared_response_count,
                    "declared_yes_students": declared_yes_students,
                    "declared_yes_ratio": round(declared_yes_ratio, 4),
                    "response_rate": round(response_participation, 4),
                    "actual_attendance": actual_attendance,
                    "no_show_rate": round(no_show_rate, 4),
                    "menu_name": " + ".join(menu_dishes),
                }
            )

            # Dish-level consumption & kitchen leftover simulation
            for dish_name in menu_dishes:
                profile = TN_DISH_BY_NAME[dish_name]
                # Dish take-rate shifts with context (mirrors TN hostel reality)
                take_rate = profile.base_take_rate
                if is_special_menu and profile.category == "special":
                    take_rate += 0.03
                if is_weekend and profile.category == "side":
                    take_rate -= 0.04
                if is_exam_period and profile.name in ("Dosa", "Idli", "Parotta"):
                    take_rate += 0.02
                if rainy_day and profile.name in ("Sambar", "Rasam", "Ven Pongal"):
                    take_rate += 0.04
                take_rate = float(np.clip(take_rate + rng.normal(0, 0.032), 0.30, 0.99))

                dish_declared_want = int(
                    np.clip(
                        round(declared_yes_students * np.clip(profile.declared_opt_in_rate + rng.normal(0, 0.025), 0.35, 0.99)),
                        1,
                        total_enrolled_students,
                    )
                )
                actual_consumed = int(max(1, round(actual_attendance * take_rate)))

                # Kitchen traditionally over-prepares using naive buffer + waste tendency
                naive_buffer = float(np.clip(1.0 + profile.waste_tendency + rng.normal(0, 0.04), 1.02, 1.42))
                prepared_portions = int(max(actual_consumed, round(actual_consumed * naive_buffer)))
                wasted_portions = int(max(0, prepared_portions - actual_consumed))

                dish_rows.append(
                    {
                        "meal_id": meal_id,
                        "meal_date": curr.isoformat(),
                        "meal_type": meal_type,
                        "dish_name": profile.name,
                        "category": profile.category,
                        "portion_grams": profile.default_portion_grams,
                        "is_veg": int(profile.is_veg),
                        "dow": dow,
                        "month": curr.month,
                        "is_weekend": is_weekend,
                        "is_holiday": is_holiday,
                        "is_pre_holiday": is_pre_holiday,
                        "is_exam_period": is_exam_period,
                        "is_special_menu": is_special_menu,
                        "is_monsoon_season": is_monsoon_season,
                        "total_enrolled_students": total_enrolled_students,
                        "declared_yes_students": declared_yes_students,
                        "declared_response_count": declared_response_count,
                        "dish_declared_want_count": dish_declared_want,
                        "actual_attendance": actual_attendance,
                        "actual_portions_consumed": actual_consumed,
                        "prepared_portions": prepared_portions,
                        "wasted_portions": wasted_portions,
                        "take_rate": round(actual_consumed / max(actual_attendance, 1), 4),
                        "waste_rate": round(wasted_portions / max(prepared_portions, 1), 4),
                    }
                )

    return pd.DataFrame(meal_rows), pd.DataFrame(dish_rows)


def save_synthetic_datasets(output_dir: Path) -> tuple[Path, Path]:
    output_dir.mkdir(parents=True, exist_ok=True)
    meals_df, dishes_df = generate_tn_synthetic_dataset()
    meals_path = output_dir / "tn_synthetic_meals.csv"
    dishes_path = output_dir / "tn_synthetic_dishes.csv"
    meals_df.to_csv(meals_path, index=False)
    dishes_df.to_csv(dishes_path, index=False)
    return meals_path, dishes_path


if __name__ == "__main__":
    out = Path(__file__).resolve().parent / "artifacts"
    m_path, d_path = save_synthetic_datasets(out)
    print(f"Generated:\n  {m_path}\n  {d_path}")
