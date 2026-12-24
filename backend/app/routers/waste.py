from datetime import timedelta
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.core.deps import require_admin, require_hostel_id
from app.core.timezone import today_ist
from app.database import get_db
from app.models.entities import (
    FoodItem,
    Meal,
    MealAttendanceScan,
    MealItem,
    PredictionSnapshot,
    User,
    WasteLog,
    WasteLogItem,
)
from app.routers.meals import serialize_meal
from app.schemas.waste import (
    DishWasteStatOut,
    SustainabilityImpactOut,
    WasteLogCreateRequest,
    WasteLogItemOut,
    WasteLogOut,
    WasteLogUpdateRequest,
    WasteStatisticOut,
)

router = APIRouter(prefix="/waste", tags=["Waste Logging & Sustainability Analytics"])


async def _load_waste_log_full(db: AsyncSession, waste_log_id: int) -> WasteLog | None:
    res = await db.execute(
        select(WasteLog)
        .options(
            selectinload(WasteLog.items).selectinload(WasteLogItem.food_item),
            selectinload(WasteLog.meal)
            .selectinload(Meal.meal_items)
            .selectinload(MealItem.food_item),
        )
        .where(WasteLog.id == waste_log_id)
    )
    return res.scalar_one_or_none()


def _serialize_waste_log(log: WasteLog) -> WasteLogOut:
    items_out: list[WasteLogItemOut] = []
    portion_map = (
        {mi.id: mi.portion_grams for mi in log.meal.meal_items} if log.meal else {}
    )
    for wi in log.items:
        pgrams = portion_map.get(wi.meal_item_id, wi.food_item.default_portion_grams if wi.food_item else 150)
        wpct = (wi.wasted_portions / wi.prepared_portions * 100.0) if wi.prepared_portions > 0 else 0.0
        items_out.append(
            WasteLogItemOut(
                id=wi.id,
                meal_item_id=wi.meal_item_id,
                food_item_id=wi.food_item_id,
                food_name=wi.food_item.name if wi.food_item else "Dish",
                portion_grams=pgrams,
                prepared_portions=wi.prepared_portions,
                served_portions=wi.served_portions,
                wasted_portions=wi.wasted_portions,
                prepared_kg=round(wi.prepared_kg, 2),
                consumed_kg=round(wi.consumed_kg, 2),
                wasted_kg=round(wi.wasted_kg, 2),
                waste_percentage=round(wpct, 1),
            )
        )
    waste_pct = (
        (log.wasted_portions / log.prepared_portions) * 100.0
        if log.prepared_portions > 0
        else 0.0
    )
    return WasteLogOut(
        id=log.id,
        meal_id=log.meal_id,
        prepared_portions=log.prepared_portions,
        served_portions=log.served_portions,
        wasted_portions=log.wasted_portions,
        prepared_kg=round(log.prepared_kg, 2),
        consumed_kg=round(log.consumed_kg, 2),
        wasted_kg=round(log.wasted_kg, 2),
        waste_percentage=round(waste_pct, 1),
        actual_attendance_count=log.actual_attendance_count,
        notes=log.notes,
        logged_by=log.logged_by,
        created_at=log.created_at,
        items=items_out,
        meals=serialize_meal(log.meal) if log.meal else None,
    )


def _validate_balance(prepared: float, served: float, wasted: float, label: str = "") -> None:
    prefix = f"{label}: " if label else ""
    if served + wasted > prepared + 0.001:
        raise HTTPException(
            status_code=400,
            detail=f"{prefix}Served + wasted portions cannot exceed prepared portions.",
        )


def _compute_kg_from_meal(meal: Meal, prepared_p: float, served_p: float, wasted_p: float) -> tuple[float, float, float]:
    avg_g = meal.average_portion_grams or 160
    return (
        round(prepared_p * avg_g / 1000.0, 3),
        round(served_p * avg_g / 1000.0, 3),
        round(wasted_p * avg_g / 1000.0, 3),
    )


async def _sync_waste_items(
    db: AsyncSession,
    waste_log: WasteLog,
    meal: Meal,
    item_inputs: list,
) -> tuple[float, float, float]:
    await db.execute(
        WasteLogItem.__table__.delete().where(WasteLogItem.waste_log_id == waste_log.id)
    )
    mi_map = {mi.id: mi for mi in meal.meal_items}
    tot_p_kg = tot_c_kg = tot_w_kg = 0.0
    for inp in item_inputs:
        mi = mi_map.get(inp.meal_item_id)
        if mi is None:
            raise HTTPException(
                status_code=400,
                detail=f"Meal item {inp.meal_item_id} does not belong to meal {meal.id}.",
            )
        fname = mi.food_item.name if mi.food_item else f"item {mi.id}"
        _validate_balance(inp.prepared_portions, inp.served_portions, inp.wasted_portions, fname)
        pgrams = mi.portion_grams or 150
        p_kg = inp.prepared_portions * pgrams / 1000.0
        c_kg = inp.served_portions * pgrams / 1000.0
        w_kg = inp.wasted_portions * pgrams / 1000.0
        tot_p_kg += p_kg
        tot_c_kg += c_kg
        tot_w_kg += w_kg
        db.add(
            WasteLogItem(
                waste_log_id=waste_log.id,
                meal_item_id=mi.id,
                food_item_id=mi.food_item_id,
                prepared_portions=inp.prepared_portions,
                served_portions=inp.served_portions,
                wasted_portions=inp.wasted_portions,
                prepared_kg=round(p_kg, 3),
                consumed_kg=round(c_kg, 3),
                wasted_kg=round(w_kg, 3),
            )
        )
    return round(tot_p_kg, 3), round(tot_c_kg, 3), round(tot_w_kg, 3)


@router.get("/meals/{meal_id}", response_model=WasteLogOut | None)
async def get_waste_log_for_meal(
    meal_id: int,
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    hostel_id = require_hostel_id(admin)
    meal = await db.get(Meal, meal_id)
    if meal is None or meal.hostel_id != hostel_id:
        raise HTTPException(status_code=404, detail="Meal not found.")
    res = await db.execute(select(WasteLog).where(WasteLog.meal_id == meal_id))
    log = res.scalar_one_or_none()
    if log is None:
        return None
    return _serialize_waste_log(log)


@router.post("", response_model=WasteLogOut, status_code=status.HTTP_201_CREATED)
async def create_waste_log(
    payload: WasteLogCreateRequest,
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    hostel_id = require_hostel_id(admin)
    meal = await db.get(Meal, payload.meal_id)
    if meal is None or meal.hostel_id != hostel_id:
        raise HTTPException(status_code=404, detail="Meal not found.")

    dup = await db.execute(select(WasteLog.id).where(WasteLog.meal_id == payload.meal_id))
    if dup.scalar_one_or_none() is not None:
        raise HTTPException(
            status_code=409, detail="A waste log has already been recorded for this meal."
        )

    _validate_balance(payload.prepared_portions, payload.served_portions, payload.wasted_portions)

    # Auto-sync actual attendance from verified barcode scans if staff left it blank
    attendance = payload.actual_attendance_count
    if attendance is None:
        scan_cnt = await db.execute(
            select(func.count(MealAttendanceScan.id)).where(
                MealAttendanceScan.meal_id == meal.id
            )
        )
        cnt = int(scan_cnt.scalar() or 0)
        attendance = cnt if cnt > 0 else None

    p_kg, c_kg, w_kg = _compute_kg_from_meal(
        meal, payload.prepared_portions, payload.served_portions, payload.wasted_portions
    )
    log = WasteLog(
        meal_id=meal.id,
        prepared_portions=payload.prepared_portions,
        served_portions=payload.served_portions,
        wasted_portions=payload.wasted_portions,
        prepared_kg=p_kg,
        consumed_kg=c_kg,
        wasted_kg=w_kg,
        actual_attendance_count=attendance,
        notes=payload.notes.strip() if payload.notes and payload.notes.strip() else None,
        logged_by=admin.id,
    )
    db.add(log)
    await db.flush()

    if payload.items:
        p_kg, c_kg, w_kg = await _sync_waste_items(db, log, meal, payload.items)
        log.prepared_kg = p_kg
        log.consumed_kg = c_kg
        log.wasted_kg = w_kg

    await db.commit()
    loaded = await _load_waste_log_full(db, log.id)
    return _serialize_waste_log(loaded or log)


@router.put("/{waste_log_id}", response_model=WasteLogOut)
async def update_waste_log(
    waste_log_id: int,
    payload: WasteLogUpdateRequest,
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    hostel_id = require_hostel_id(admin)
    log = await db.get(WasteLog, waste_log_id)
    if log is None:
        raise HTTPException(status_code=404, detail="Waste log not found.")
    meal = await db.get(Meal, log.meal_id)
    if meal is None or meal.hostel_id != hostel_id:
        raise HTTPException(status_code=404, detail="Associated meal not found.")

    _validate_balance(payload.prepared_portions, payload.served_portions, payload.wasted_portions)
    p_kg, c_kg, w_kg = _compute_kg_from_meal(
        meal, payload.prepared_portions, payload.served_portions, payload.wasted_portions
    )

    log.prepared_portions = payload.prepared_portions
    log.served_portions = payload.served_portions
    log.wasted_portions = payload.wasted_portions
    log.prepared_kg = p_kg
    log.consumed_kg = c_kg
    log.wasted_kg = w_kg
    log.actual_attendance_count = payload.actual_attendance_count
    log.notes = payload.notes.strip() if payload.notes and payload.notes.strip() else None

    if payload.items:
        p_kg, c_kg, w_kg = await _sync_waste_items(db, log, meal, payload.items)
        log.prepared_kg = p_kg
        log.consumed_kg = c_kg
        log.wasted_kg = w_kg

    await db.commit()
    db.expire_all()
    loaded = await _load_waste_log_full(db, waste_log_id)
    return _serialize_waste_log(loaded or log)


@router.get("/statistics", response_model=list[WasteStatisticOut])
async def get_waste_statistics(
    days: int = Query(default=7, ge=1, le=365),
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    hostel_id = require_hostel_id(admin)
    cutoff = today_ist() - timedelta(days=days - 1)
    res = await db.execute(
        select(
            Meal.meal_date,
            func.count(WasteLog.id),
            func.sum(WasteLog.prepared_portions),
            func.sum(WasteLog.served_portions),
            func.sum(WasteLog.wasted_portions),
            func.sum(WasteLog.prepared_kg),
            func.sum(WasteLog.consumed_kg),
            func.sum(WasteLog.wasted_kg),
        )
        .join(Meal, Meal.id == WasteLog.meal_id)
        .where(Meal.hostel_id == hostel_id, Meal.meal_date >= cutoff)
        .group_by(Meal.meal_date)
        .order_by(Meal.meal_date.asc())
    )
    out: list[WasteStatisticOut] = []
    for mdate, cnt, prep, serv, wast, p_kg, c_kg, w_kg in res.all():
        prep_f = float(prep or 0.0)
        wast_f = float(wast or 0.0)
        out.append(
            WasteStatisticOut(
                meal_date=mdate.isoformat(),
                meals_logged=int(cnt or 0),
                prepared_portions=round(prep_f, 1),
                served_portions=round(float(serv or 0.0), 1),
                wasted_portions=round(wast_f, 1),
                prepared_kg=round(float(p_kg or 0.0), 2),
                consumed_kg=round(float(c_kg or 0.0), 2),
                wasted_kg=round(float(w_kg or 0.0), 2),
                waste_percentage=round((wast_f / prep_f * 100.0) if prep_f > 0 else 0.0, 1),
            )
        )
    return out


@router.get("/sustainability-impact", response_model=SustainabilityImpactOut)
async def get_sustainability_impact(
    days: int = Query(default=30, ge=1, le=365),
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    """SDG 12.3/12.5 resource impact + dish-level waste + prediction error tracking."""
    hostel_id = require_hostel_id(admin)
    cutoff = today_ist() - timedelta(days=days - 1)

    logs_res = await db.execute(
        select(WasteLog, Meal)
        .join(Meal, Meal.id == WasteLog.meal_id)
        .where(Meal.hostel_id == hostel_id, Meal.meal_date >= cutoff)
    )
    rows = logs_res.all()
    tot_p_kg = sum(float(l.prepared_kg or 0.0) for l, _ in rows)
    tot_c_kg = sum(float(l.consumed_kg or 0.0) for l, _ in rows)
    tot_w_kg = sum(float(l.wasted_kg or 0.0) for l, _ in rows)

    # Dish-level waste aggregation & resource loss (INR, water liters, CO2 kg)
    dish_res = await db.execute(
        select(
            FoodItem.id,
            FoodItem.name,
            FoodItem.category,
            FoodItem.avg_cost_per_kg_inr,
            FoodItem.water_liters_per_kg,
            FoodItem.co2_kg_per_kg,
            func.count(WasteLogItem.id),
            func.sum(WasteLogItem.prepared_kg),
            func.sum(WasteLogItem.consumed_kg),
            func.sum(WasteLogItem.wasted_kg),
        )
        .join(WasteLogItem, WasteLogItem.food_item_id == FoodItem.id)
        .join(WasteLog, WasteLog.id == WasteLogItem.waste_log_id)
        .join(Meal, Meal.id == WasteLog.meal_id)
        .where(Meal.hostel_id == hostel_id, Meal.meal_date >= cutoff)
        .group_by(
            FoodItem.id,
            FoodItem.name,
            FoodItem.category,
            FoodItem.avg_cost_per_kg_inr,
            FoodItem.water_liters_per_kg,
            FoodItem.co2_kg_per_kg,
        )
        .order_by(func.sum(WasteLogItem.wasted_kg).desc())
    )
    dish_breakdown: list[DishWasteStatOut] = []
    cost_wasted = water_wasted = co2_wasted = 0.0
    for fid, fname, cat, c_inr, wat, co2, cnt, p_kg, c_kg, w_kg in dish_res.all():
        pk = float(p_kg or 0.0)
        ck = float(c_kg or 0.0)
        wk = float(w_kg or 0.0)
        cost_wasted += wk * float(c_inr or 90.0)
        water_wasted += wk * float(wat or 1500.0)
        co2_wasted += wk * float(co2 or 2.0)
        dish_breakdown.append(
            DishWasteStatOut(
                food_item_id=fid,
                food_name=fname,
                category=cat,
                meals_served=int(cnt or 0),
                prepared_kg=round(pk, 2),
                consumed_kg=round(ck, 2),
                wasted_kg=round(wk, 2),
                waste_percentage=round((wk / pk * 100.0) if pk > 0 else 0.0, 1),
            )
        )

    # Fallback resource estimates if only meal-level waste logs exist
    if not dish_breakdown and tot_w_kg > 0:
        cost_wasted = tot_w_kg * 90.0
        water_wasted = tot_w_kg * 1550.0
        co2_wasted = tot_w_kg * 1.9

    # Prediction error comparison against saved snapshots (scoped to hostel)
    att_err_res = await db.execute(
        select(PredictionSnapshot.expected_attendance, WasteLog.actual_attendance_count)
        .join(WasteLog, WasteLog.meal_id == PredictionSnapshot.meal_id)
        .join(Meal, Meal.id == WasteLog.meal_id)
        .where(
            Meal.hostel_id == hostel_id,
            PredictionSnapshot.food_item_id.is_(None),
            WasteLog.actual_attendance_count.is_not(None),
        )
    )
    att_errs = [abs(p - a) for p, a in att_err_res.all() if a is not None]

    dish_err_res = await db.execute(
        select(PredictionSnapshot.expected_demand, WasteLogItem.served_portions)
        .join(WasteLog, WasteLog.meal_id == PredictionSnapshot.meal_id)
        .join(Meal, Meal.id == WasteLog.meal_id)
        .join(
            WasteLogItem,
            (WasteLogItem.waste_log_id == WasteLog.id)
            & (WasteLogItem.food_item_id == PredictionSnapshot.food_item_id),
        )
        .where(Meal.hostel_id == hostel_id, PredictionSnapshot.food_item_id.is_not(None))
    )
    dish_errs = [abs(p - a) for p, a in dish_err_res.all()]

    return SustainabilityImpactOut(
        days=days,
        total_meals_logged=len(rows),
        total_prepared_kg=round(tot_p_kg, 2),
        total_consumed_kg=round(tot_c_kg, 2),
        total_wasted_kg=round(tot_w_kg, 2),
        overall_waste_pct=round((tot_w_kg / tot_p_kg * 100.0) if tot_p_kg > 0 else 0.0, 1),
        estimated_cost_wasted_inr=round(cost_wasted, 0),
        estimated_water_wasted_liters=round(water_wasted, 0),
        estimated_co2_wasted_kg=round(co2_wasted, 1),
        avg_attendance_mae=round(sum(att_errs) / len(att_errs), 2) if att_errs else None,
        avg_dish_mae=round(sum(dish_errs) / len(dish_errs), 2) if dish_errs else None,
        dish_breakdown=dish_breakdown,
    )


@router.get("/logs", response_model=list[WasteLogOut])
async def list_waste_logs(
    limit: int = Query(default=20, ge=1, le=100),
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    hostel_id = require_hostel_id(admin)
    res = await db.execute(
        select(WasteLog)
        .join(Meal, Meal.id == WasteLog.meal_id)
        .where(Meal.hostel_id == hostel_id)
        .order_by(WasteLog.created_at.desc())
        .limit(limit)
    )
    return [_serialize_waste_log(l) for l in res.scalars().all()]
