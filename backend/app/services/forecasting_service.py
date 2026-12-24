from __future__ import annotations

import math
from datetime import timedelta
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.timezone import today_ist
from app.ml.predictor import predictor
from app.models.entities import (
    AcademicCalendarEvent,
    FoodItem,
    FoodResponse,
    Hostel,
    Meal,
    MealItem,
    PredictionSnapshot,
    WasteLog,
    WasteLogItem,
)
from app.schemas.prediction import FoodPredictionOut, MealForecastOut


async def get_hostel_settings(db: AsyncSession, hostel_id: int | None = None) -> Hostel:
    if hostel_id is not None:
        hostel = await db.get(Hostel, hostel_id)
        if hostel is not None:
            return hostel
        raise LookupError(f"Hostel id={hostel_id} not found.")

    res = await db.execute(select(Hostel).order_by(Hostel.id.asc()).limit(1))
    hostel = res.scalar_one_or_none()
    if hostel is None:
        hostel = Hostel(
            college_name="FReduce Engineering College",
            hostel_name="Block A - Men's Hostel",
            hostel_code="BLK-A",
            total_enrolled_students=800,
            default_safety_margin_pct=0.05,
            timezone="Asia/Kolkata",
        )
        db.add(hostel)
        await db.commit()
        await db.refresh(hostel)
    return hostel


async def _get_calendar_flags(db: AsyncSession, meal_date) -> tuple[bool, bool, bool, bool, bool, str]:
    prev_day = meal_date - timedelta(days=1)
    next_day = meal_date + timedelta(days=1)
    res = await db.execute(
        select(AcademicCalendarEvent).where(
            AcademicCalendarEvent.event_date.in_([prev_day, meal_date, next_day])
        )
    )
    events = {ev.event_date: ev for ev in res.scalars().all()}

    ev_today = events.get(meal_date)
    ev_next = events.get(next_day)
    ev_prev = events.get(prev_day)

    is_holiday = ev_today is not None and ev_today.event_type in ("holiday", "semester_break")
    is_exam = ev_today is not None and ev_today.event_type == "exam_period"
    is_special_day = ev_today is not None and ev_today.event_type == "special_day"
    is_pre_holiday = (
        not is_holiday
        and ev_next is not None
        and ev_next.event_type in ("holiday", "semester_break")
    )
    is_post_holiday = (
        not is_holiday
        and ev_prev is not None
        and ev_prev.event_type in ("holiday", "semester_break")
    )

    if ev_today is not None:
        label = f"{ev_today.name} ({ev_today.event_type.replace('_', ' ').title()})"
    elif is_pre_holiday and ev_next is not None:
        label = f"Day before {ev_next.name}"
    elif meal_date.weekday() >= 5:
        label = "Weekend"
    else:
        label = "Regular Academic Day"

    return is_holiday, is_pre_holiday, is_post_holiday, is_exam, is_special_day, label


async def _get_rolling_meal_rates(
    db: AsyncSession, hostel_id: int | None, meal_type: str, dow: int, enrolled: int
) -> tuple[float | None, float | None]:
    cutoff = today_ist() - timedelta(days=45)
    stmt = (
        select(Meal.meal_date, WasteLog.actual_attendance_count)
        .join(WasteLog, WasteLog.meal_id == Meal.id)
        .where(
            Meal.meal_type == meal_type,
            Meal.meal_date >= cutoff,
            WasteLog.actual_attendance_count.is_not(None),
        )
    )
    if hostel_id is not None:
        stmt = stmt.where(Meal.hostel_id == hostel_id)
    res = await db.execute(stmt.order_by(Meal.meal_date.desc()).limit(28))
    rows = res.all()
    if len(rows) < 5:
        # Use ML model priors if live DB history is still small
        return None, None

    rates_all = [r[1] / max(enrolled, 1) for r in rows[:7]]
    rates_dow = [r[1] / max(enrolled, 1) for r in rows if r[0].weekday() == dow]
    r7 = sum(rates_all) / len(rates_all)
    r28 = sum(rates_dow) / len(rates_dow) if len(rates_dow) >= 2 else r7
    return r7, r28


async def _get_dish_history_rates(
    db: AsyncSession, hostel_id: int | None, food_item_ids: list[int]
) -> dict[int, tuple[float | None, float | None]]:
    if not food_item_ids:
        return {}
    stmt = (
        select(
            WasteLogItem.food_item_id,
            WasteLogItem.prepared_portions,
            WasteLogItem.served_portions,
            WasteLogItem.wasted_portions,
            WasteLog.actual_attendance_count,
        )
        .join(WasteLog, WasteLog.id == WasteLogItem.waste_log_id)
        .join(Meal, Meal.id == WasteLog.meal_id)
        .where(WasteLogItem.food_item_id.in_(food_item_ids))
    )
    if hostel_id is not None:
        stmt = stmt.where(Meal.hostel_id == hostel_id)
    res = await db.execute(stmt)
    buckets: dict[int, list[tuple[float, float, float, int | None]]] = {}
    for fid, prep, served, wasted, att in res.all():
        buckets.setdefault(fid, []).append((prep, served, wasted, att))

    out: dict[int, tuple[float | None, float | None]] = {}
    for fid in food_item_ids:
        rows = buckets.get(fid, [])
        if len(rows) < 3:
            out[fid] = (None, None)
            continue
        take_vals = [
            min(1.0, served / att) for _, served, _, att in rows if att and att > 0
        ]
        waste_vals = [
            min(0.6, wasted / prep) for prep, _, wasted, _ in rows if prep > 0
        ]
        t_rate = sum(take_vals) / len(take_vals) if take_vals else None
        w_rate = sum(waste_vals) / len(waste_vals) if waste_vals else None
        out[fid] = (t_rate, w_rate)
    return out


async def compute_meal_forecast(
    db: AsyncSession,
    meal: Meal,
    *,
    safety_blend: float = 0.35,
    persist_snapshot: bool = False,
) -> MealForecastOut:
    setting = await get_hostel_settings(db, meal.hostel_id)
    enrolled = max(setting.total_enrolled_students, 1)

    meal_item_ids = [mi.id for mi in meal.meal_items]
    food_item_ids = [mi.food_item_id for mi in meal.meal_items]

    # Query student-level declared responses for this meal
    declared_yes_students = 0
    declared_response_count = 0
    dish_want_counts: dict[int, int] = {}

    if meal_item_ids:
        # Distinct students who responded at all and who marked at least one WANT
        resp_res = await db.execute(
            select(FoodResponse.user_id, FoodResponse.meal_item_id, FoodResponse.wants_food)
            .where(FoodResponse.meal_item_id.in_(meal_item_ids))
        )
        per_user_wants: dict[str, bool] = {}
        item_to_food = {mi.id: mi.food_item_id for mi in meal.meal_items}
        for uid, mi_id, wants in resp_res.all():
            per_user_wants[uid] = per_user_wants.get(uid, False) or bool(wants)
            if wants:
                fid = item_to_food[mi_id]
                dish_want_counts[fid] = dish_want_counts.get(fid, 0) + 1
        declared_response_count = len(per_user_wants)
        declared_yes_students = sum(1 for v in per_user_wants.values() if v)

    is_holiday, is_pre_holiday, is_post_holiday, is_exam, is_special_day, cal_label = (
        await _get_calendar_flags(db, meal.meal_date)
    )
    dow = meal.meal_date.weekday()
    is_weekend = dow >= 5
    is_monsoon = meal.meal_date.month in (10, 11, 12)
    is_special_menu = bool(meal.is_special_menu or is_special_day)

    r7, r28 = await _get_rolling_meal_rates(db, meal.hostel_id, meal.meal_type, dow, enrolled)

    # IMPORTANT: When only a small pilot subset of students responds via the app
    # compared to hostel strength (e.g. demo with 25 students out of 800 enrolled),
    # scale up the declared ratio cleanly so ML doesn't confuse pilot headcount
    # with an empty 800-student hostel!
    pilot_mode = 0 < declared_response_count < max(20, int(enrolled * 0.20))
    if pilot_mode:
        scaled_declared_yes = int(
            round((declared_yes_students / declared_response_count) * enrolled * 0.85)
        )
        scaled_response_count = int(round(enrolled * 0.85))
    else:
        scaled_declared_yes = declared_yes_students
        scaled_response_count = declared_response_count

    exp_att, att_p85, mode, att_factors = predictor.predict_attendance(
        meal_type=meal.meal_type,
        dow=dow,
        month=meal.meal_date.month,
        is_weekend=is_weekend,
        is_holiday=is_holiday,
        is_pre_holiday=is_pre_holiday,
        is_post_holiday=is_post_holiday,
        is_exam_period=is_exam,
        is_special_day=is_special_day,
        is_special_menu=is_special_menu,
        is_monsoon_season=is_monsoon,
        total_enrolled_students=enrolled,
        declared_response_count=scaled_response_count,
        declared_yes_students=scaled_declared_yes,
        rolling_7_meal_att_rate=r7,
        rolling_28_meal_dow_att_rate=r28,
    )

    if pilot_mode:
        att_factors.append(
            f"Pilot scaling active ({declared_response_count}/{enrolled} students responded so far)"
        )

    dish_hist = await _get_dish_history_rates(db, meal.hostel_id, food_item_ids)
    dishes_out: list[FoodPredictionOut] = []

    for mi in meal.meal_items:
        fi: FoodItem = mi.food_item
        raw_want = dish_want_counts.get(fi.id, 0)
        # In pilot mode scale dish opt-in count consistently with attendance scale
        if pilot_mode and declared_response_count > 0:
            scaled_want = int(round((raw_want / declared_response_count) * enrolled * 0.85))
        else:
            scaled_want = raw_want

        t_rate, w_rate = dish_hist.get(fi.id, (None, None))
        d_pred = predictor.predict_dish(
            dish_name=fi.name,
            category=fi.category,
            portion_grams=mi.portion_grams or fi.default_portion_grams,
            is_veg=fi.is_veg,
            meal_type=meal.meal_type,
            dow=dow,
            is_weekend=is_weekend,
            is_holiday=is_holiday,
            is_pre_holiday=is_pre_holiday,
            is_exam_period=is_exam,
            is_special_menu=is_special_menu,
            is_monsoon_season=is_monsoon,
            expected_attendance=exp_att,
            declared_yes_students=scaled_declared_yes,
            dish_declared_want_count=scaled_want,
            safety_blend=safety_blend,
            hist_dish_take_rate=t_rate,
            hist_dish_waste_rate=w_rate,
        )

        # In direct per-item view keep actual raw confirmed_want_count visible
        dishes_out.append(
            FoodPredictionOut(
                food_item_id=fi.id,
                food_name=fi.name,
                category=fi.category,
                portion_grams=float(mi.portion_grams or fi.default_portion_grams),
                confirmed_want_count=raw_want,
                historical_no_show_rate=d_pred["historical_no_show_rate"],
                expected_demand=d_pred["expected_demand"],
                p85_upper_demand=d_pred["p85_upper_demand"],
                safety_margin_portions=d_pred["safety_margin_portions"],
                recommended_portions=d_pred["recommended_portions"],
                recommended_grams=d_pred["recommended_grams"],
                prediction_mode=d_pred["prediction_mode"],
                model_version=d_pred["model_version"],
                confidence_score=d_pred["confidence_score"],
                historical_take_rate=d_pred["historical_take_rate"],
                historical_waste_rate=d_pred["historical_waste_rate"],
                explanation_factors=d_pred["explanation_factors"],
            )
        )

    avg_conf = (
        round(sum(d.confidence_score for d in dishes_out) / len(dishes_out), 3)
        if dishes_out
        else 0.72
    )
    model_version = predictor.metadata.get("champion_version", "heuristic-v1") if mode == "ml" else "heuristic-v1"

    if persist_snapshot and dishes_out:
        # Refresh latest snapshot for this meal to keep live error evaluation clean
        await db.execute(
            PredictionSnapshot.__table__.delete().where(PredictionSnapshot.meal_id == meal.id)
        )
        db.add(
            PredictionSnapshot(
                meal_id=meal.id,
                food_item_id=None,
                model_version=model_version,
                prediction_mode=mode,
                confirmed_want_count=declared_yes_students,
                expected_attendance=round(exp_att, 2),
                expected_demand=round(exp_att, 2),
                p85_upper_demand=round(att_p85, 2),
                safety_margin_portions=max(0, int(math.ceil(att_p85 - exp_att))),
                recommended_portions=int(round(exp_att)),
                recommended_grams=0.0,
                confidence_score=avg_conf,
                factors_json=att_factors,
            )
        )
        for d in dishes_out:
            db.add(
                PredictionSnapshot(
                    meal_id=meal.id,
                    food_item_id=d.food_item_id,
                    model_version=d.model_version,
                    prediction_mode=d.prediction_mode,
                    confirmed_want_count=d.confirmed_want_count,
                    expected_attendance=round(exp_att, 2),
                    expected_demand=d.expected_demand,
                    p85_upper_demand=d.p85_upper_demand,
                    safety_margin_portions=d.safety_margin_portions,
                    recommended_portions=d.recommended_portions,
                    recommended_grams=d.recommended_grams,
                    confidence_score=d.confidence_score,
                    factors_json=d.explanation_factors,
                )
            )
        await db.commit()

    return MealForecastOut(
        meal_id=meal.id,
        meal_date=meal.meal_date.isoformat(),
        meal_type=meal.meal_type,
        menu_name=meal.menu_name,
        total_enrolled_students=enrolled,
        declared_yes_students=declared_yes_students,
        declared_response_count=declared_response_count,
        expected_attendance=int(round(exp_att)),
        expected_attendance_p85=int(math.ceil(att_p85)),
        safety_blend=safety_blend,
        calendar_context=cal_label,
        prediction_mode=mode,
        model_version=model_version,
        confidence_score=avg_conf,
        explanation_factors=att_factors,
        dishes=dishes_out,
    )
