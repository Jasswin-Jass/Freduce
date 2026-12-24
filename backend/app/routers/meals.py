from datetime import date, timedelta
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.core.deps import get_current_user, require_admin, require_hostel_id
from app.core.timezone import ensure_utc, today_ist
from app.database import get_db
from app.models.entities import FoodItem, FoodResponse, Meal, MealItem, User, WasteLog
from app.schemas.meal import (
    DuplicateCheckResponse,
    MealCreateRequest,
    MealEditDataOut,
    MealItemEditOut,
    MealItemOut,
    MealOut,
    MealUpdateRequest,
)

router = APIRouter(prefix="/meals", tags=["Meals & Menu Management"])


async def _load_meal_with_items(db: AsyncSession, meal_id: int) -> Meal | None:
    res = await db.execute(
        select(Meal)
        .options(selectinload(Meal.meal_items).selectinload(MealItem.food_item))
        .where(Meal.id == meal_id)
    )
    return res.scalar_one_or_none()


def serialize_meal(meal: Meal) -> MealOut:
    items = [
        MealItemOut(
            id=mi.id,
            meal_id=mi.meal_id,
            food_item_id=mi.food_item_id,
            portion_grams=mi.portion_grams,
            created_at=mi.created_at,
            food_items=mi.food_item,
        )
        for mi in meal.meal_items
    ]
    return MealOut(
        id=meal.id,
        hostel_id=meal.hostel_id,
        meal_date=meal.meal_date.isoformat(),
        meal_type=meal.meal_type,
        menu_name=meal.menu_name,
        average_portion_grams=meal.average_portion_grams,
        response_deadline=meal.response_deadline,
        is_special_menu=meal.is_special_menu,
        created_at=meal.created_at,
        meal_items=items,
    )


@router.get("/today", response_model=list[MealOut])
async def get_today_meals(
    meal_date: date | None = Query(default=None),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    hostel_id = require_hostel_id(user)
    target_date = meal_date or today_ist()
    res = await db.execute(
        select(Meal)
        .where(Meal.hostel_id == hostel_id, Meal.meal_date == target_date)
        .order_by(Meal.created_at.asc(), Meal.id.asc())
    )
    return [serialize_meal(m) for m in res.scalars().all()]


@router.get("/upcoming", response_model=list[MealOut])
async def get_upcoming_meals(
    days: int | None = Query(default=None, ge=1, le=90),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # Strictly honors Asia/Kolkata AND actually applies `days` filter!
    hostel_id = require_hostel_id(user)
    start_date = today_ist()
    stmt = select(Meal).where(Meal.hostel_id == hostel_id, Meal.meal_date >= start_date)
    if days is not None:
        end_date = start_date + timedelta(days=days - 1)
        stmt = stmt.where(Meal.meal_date <= end_date)
    stmt = stmt.order_by(Meal.meal_date.asc(), Meal.id.asc())
    res = await db.execute(stmt)
    return [serialize_meal(m) for m in res.scalars().all()]


@router.get("/check-duplicate", response_model=DuplicateCheckResponse)
async def check_duplicate_meal(
    meal_date: date,
    meal_type: str,
    exclude_meal_id: int | None = None,
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    hostel_id = require_hostel_id(admin)
    stmt = select(Meal.id).where(
        Meal.hostel_id == hostel_id,
        Meal.meal_date == meal_date,
        Meal.meal_type == meal_type.lower(),
    )
    if exclude_meal_id is not None:
        stmt = stmt.where(Meal.id != exclude_meal_id)
    res = await db.execute(stmt)
    return DuplicateCheckResponse(exists=res.scalar_one_or_none() is not None)


@router.get("/{meal_id}", response_model=MealOut)
async def get_meal_detail(
    meal_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    hostel_id = require_hostel_id(user)
    meal = await db.get(Meal, meal_id)
    if meal is None or meal.hostel_id != hostel_id:
        raise HTTPException(status_code=404, detail="Meal not found.")
    return serialize_meal(meal)


@router.get("/{meal_id}/edit-data", response_model=MealEditDataOut)
async def get_meal_edit_data(
    meal_id: int,
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    hostel_id = require_hostel_id(admin)
    meal = await db.get(Meal, meal_id)
    if meal is None or meal.hostel_id != hostel_id:
        raise HTTPException(status_code=404, detail="Meal not found.")

    waste_res = await db.execute(select(WasteLog.id).where(WasteLog.meal_id == meal_id))
    has_waste_log = waste_res.scalar_one_or_none() is not None
    is_past_meal = meal.meal_date < today_ist()

    item_ids = [mi.id for mi in meal.meal_items]
    counts: dict[int, int] = {}
    if item_ids:
        cnt_res = await db.execute(
            select(FoodResponse.meal_item_id, func.count(FoodResponse.id))
            .where(FoodResponse.meal_item_id.in_(item_ids))
            .group_by(FoodResponse.meal_item_id)
        )
        counts = {mid: int(c) for mid, c in cnt_res.all()}

    edit_items = [
        MealItemEditOut(
            id=mi.id,
            food_item_id=mi.food_item_id,
            food_name=mi.food_item.name if mi.food_item else "Food Item",
            portion_grams=mi.portion_grams,
            has_responses=counts.get(mi.id, 0) > 0,
            response_count=counts.get(mi.id, 0),
        )
        for mi in meal.meal_items
    ]
    return MealEditDataOut(
        meal=serialize_meal(meal),
        items=edit_items,
        has_waste_log=has_waste_log,
        is_past_meal=is_past_meal,
    )


@router.post("", response_model=MealOut, status_code=status.HTTP_201_CREATED)
async def create_meal(
    payload: MealCreateRequest,
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    """Atomic single-transaction meal + meal_items creation (fixes non-atomic client writes)."""
    hostel_id = require_hostel_id(admin)
    dup = await db.execute(
        select(Meal.id).where(
            Meal.hostel_id == hostel_id,
            Meal.meal_date == payload.meal_date,
            Meal.meal_type == payload.meal_type.lower(),
        )
    )
    if dup.scalar_one_or_none() is not None:
        raise HTTPException(
            status_code=409,
            detail=f"A {payload.meal_type} meal already exists for {payload.meal_date.isoformat()} in your hostel.",
        )

    avg_grams = round(sum(i.portion_grams for i in payload.items) / len(payload.items))
    meal = Meal(
        hostel_id=hostel_id,
        meal_date=payload.meal_date,
        meal_type=payload.meal_type.lower(),
        menu_name=payload.menu_name.strip(),
        average_portion_grams=avg_grams,
        response_deadline=ensure_utc(payload.response_deadline),
        is_special_menu=payload.is_special_menu,
    )
    db.add(meal)
    await db.flush()

    seen_food_ids: set[int] = set()
    for item in payload.items:
        if item.food_item_id in seen_food_ids:
            raise HTTPException(status_code=400, detail="Duplicate food item in meal list.")
        seen_food_ids.add(item.food_item_id)
        fi = await db.get(FoodItem, item.food_item_id)
        if fi is None:
            raise HTTPException(
                status_code=400, detail=f"Food item id={item.food_item_id} not found."
            )
        db.add(
            MealItem(
                meal_id=meal.id,
                food_item_id=item.food_item_id,
                portion_grams=item.portion_grams,
            )
        )

    await db.commit()
    loaded = await _load_meal_with_items(db, meal.id)
    return serialize_meal(loaded or meal)


@router.put("/{meal_id}", response_model=MealOut)
async def update_meal(
    meal_id: int,
    payload: MealUpdateRequest,
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    hostel_id = require_hostel_id(admin)
    meal = await db.get(Meal, meal_id)
    if meal is None or meal.hostel_id != hostel_id:
        raise HTTPException(status_code=404, detail="Meal not found.")

    if meal.waste_log is not None:
        raise HTTPException(
            status_code=409,
            detail="Cannot edit menu after post-meal waste has already been recorded.",
        )
    if meal.meal_date < today_ist():
        raise HTTPException(
            status_code=409,
            detail="Cannot edit a past meal.",
        )

    if payload.item_ids_to_delete:
        resp_check = await db.execute(
            select(FoodResponse.id).where(
                FoodResponse.meal_item_id.in_(payload.item_ids_to_delete)
            )
        )
        if resp_check.first() is not None:
            raise HTTPException(
                status_code=409,
                detail="Cannot remove food items that already have student responses.",
            )
        await db.execute(
            MealItem.__table__.delete().where(
                MealItem.id.in_(payload.item_ids_to_delete),
                MealItem.meal_id == meal_id,
            )
        )

    meal.menu_name = payload.menu_name.strip()
    meal.response_deadline = ensure_utc(payload.response_deadline)
    if payload.is_special_menu is not None:
        meal.is_special_menu = payload.is_special_menu
    meal.average_portion_grams = round(
        sum(i.portion_grams for i in payload.current_items) / len(payload.current_items)
    )

    existing_map = {mi.id: mi for mi in meal.meal_items}
    for item in payload.current_items:
        if item.id is not None and item.id in existing_map:
            existing_map[item.id].portion_grams = item.portion_grams
        else:
            db.add(
                MealItem(
                    meal_id=meal.id,
                    food_item_id=item.food_item_id,
                    portion_grams=item.portion_grams,
                )
            )

    await db.commit()
    db.expire_all()
    loaded = await _load_meal_with_items(db, meal_id)
    return serialize_meal(loaded or meal)
