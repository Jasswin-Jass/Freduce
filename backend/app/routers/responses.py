from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import case, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_current_user, require_admin, require_hostel_id
from app.core.timezone import is_deadline_passed, now_utc
from app.database import get_db
from app.models.entities import (
    Course,
    FoodItem,
    FoodResponse,
    Meal,
    MealItem,
    StudyYear,
    User,
)
from app.schemas.meal import (
    CourseYearDemandOut,
    FoodResponseOut,
    MealFoodDemandOut,
    SaveResponsesRequest,
)

router = APIRouter(tags=["Student Responses & Demand"])


@router.get("/meals/{meal_id}/my-responses", response_model=list[FoodResponseOut])
async def get_my_responses(
    meal_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    hostel_id = require_hostel_id(user)
    meal = await db.get(Meal, meal_id)
    if meal is None or meal.hostel_id != hostel_id:
        raise HTTPException(status_code=404, detail="Meal not found.")
    res = await db.execute(
        select(FoodResponse)
        .join(MealItem, MealItem.id == FoodResponse.meal_item_id)
        .where(MealItem.meal_id == meal_id, FoodResponse.user_id == user.id)
    )
    return [
        FoodResponseOut(
            id=r.id,
            meal_item_id=r.meal_item_id,
            user_id=r.user_id,
            wants_food=r.wants_food,
            responded_at=r.responded_at,
        )
        for r in res.scalars().all()
    ]


@router.put("/responses", response_model=list[FoodResponseOut])
async def save_student_responses(
    payload: SaveResponsesRequest,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    hostel_id = require_hostel_id(user)
    meal = await db.get(Meal, payload.meal_id)
    if meal is None:
        raise HTTPException(status_code=404, detail="Meal not found.")
    if meal.hostel_id != hostel_id:
        raise HTTPException(
            status_code=403,
            detail="You can only submit meal responses for your own hostel.",
        )
    if is_deadline_passed(meal.response_deadline):
        raise HTTPException(
            status_code=403,
            detail="Responses are closed for this meal as the response deadline has passed.",
        )

    valid_item_ids = {mi.id for mi in meal.meal_items}
    saved: list[FoodResponse] = []
    ts = now_utc()

    for meal_item_id, wants_food in payload.responses.items():
        if meal_item_id not in valid_item_ids:
            raise HTTPException(
                status_code=400,
                detail=f"Meal item {meal_item_id} does not belong to meal {payload.meal_id}.",
            )
        res = await db.execute(
            select(FoodResponse).where(
                FoodResponse.meal_item_id == meal_item_id,
                FoodResponse.user_id == user.id,
            )
        )
        existing = res.scalar_one_or_none()
        if existing is None:
            existing = FoodResponse(
                meal_item_id=meal_item_id,
                user_id=user.id,
                wants_food=bool(wants_food),
                responded_at=ts,
            )
            db.add(existing)
        else:
            existing.wants_food = bool(wants_food)
            existing.responded_at = ts
        saved.append(existing)

    await db.commit()
    for r in saved:
        await db.refresh(r)
    return [
        FoodResponseOut(
            id=r.id,
            meal_item_id=r.meal_item_id,
            user_id=r.user_id,
            wants_food=r.wants_food,
            responded_at=r.responded_at,
        )
        for r in saved
    ]


@router.get("/dashboard/meals/{meal_id}/demand", response_model=list[MealFoodDemandOut])
async def get_meal_food_demand(
    meal_id: int,
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    hostel_id = require_hostel_id(admin)
    meal = await db.get(Meal, meal_id)
    if meal is None or meal.hostel_id != hostel_id:
        raise HTTPException(status_code=404, detail="Meal not found.")

    wants_expr = func.sum(case((FoodResponse.wants_food.is_(True), 1), else_=0))
    dont_wants_expr = func.sum(case((FoodResponse.wants_food.is_(False), 1), else_=0))

    res = await db.execute(
        select(
            FoodItem.id,
            FoodItem.name,
            MealItem.portion_grams,
            func.coalesce(wants_expr, 0),
            func.coalesce(dont_wants_expr, 0),
            func.count(FoodResponse.id),
        )
        .join(MealItem, MealItem.food_item_id == FoodItem.id)
        .outerjoin(FoodResponse, FoodResponse.meal_item_id == MealItem.id)
        .where(MealItem.meal_id == meal_id)
        .group_by(FoodItem.id, FoodItem.name, MealItem.portion_grams)
        .order_by(FoodItem.name.asc())
    )
    return [
        MealFoodDemandOut(
            food_item_id=fid,
            food_name=fname,
            portion_grams=float(pgrams or 0),
            wants_count=int(wc or 0),
            doesnt_want_count=int(dwc or 0),
            total_responses=int(tot or 0),
        )
        for fid, fname, pgrams, wc, dwc, tot in res.all()
    ]


@router.get(
    "/dashboard/meals/{meal_id}/demand-by-course-year",
    response_model=list[CourseYearDemandOut],
)
async def get_meal_demand_by_course_year(
    meal_id: int,
    course_id: int | None = Query(default=None),
    study_year_id: int | None = Query(default=None),
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    hostel_id = require_hostel_id(admin)
    meal = await db.get(Meal, meal_id)
    if meal is None or meal.hostel_id != hostel_id:
        raise HTTPException(status_code=404, detail="Meal not found.")

    wants_expr = func.sum(case((FoodResponse.wants_food.is_(True), 1), else_=0))
    dont_wants_expr = func.sum(case((FoodResponse.wants_food.is_(False), 1), else_=0))

    stmt = (
        select(
            FoodItem.id,
            FoodItem.name,
            Course.id,
            Course.code,
            Course.name,
            StudyYear.id,
            StudyYear.label,
            func.coalesce(wants_expr, 0),
            func.coalesce(dont_wants_expr, 0),
        )
        .join(MealItem, MealItem.food_item_id == FoodItem.id)
        .join(FoodResponse, FoodResponse.meal_item_id == MealItem.id)
        .join(User, User.id == FoodResponse.user_id)
        .outerjoin(Course, Course.id == User.course_id)
        .outerjoin(StudyYear, StudyYear.id == User.study_year_id)
        .where(MealItem.meal_id == meal_id, User.hostel_id == hostel_id)
    )
    if course_id is not None:
        stmt = stmt.where(User.course_id == course_id)
    if study_year_id is not None:
        stmt = stmt.where(User.study_year_id == study_year_id)

    stmt = stmt.group_by(
        FoodItem.id,
        FoodItem.name,
        Course.id,
        Course.code,
        Course.name,
        StudyYear.id,
        StudyYear.label,
    ).order_by(FoodItem.name.asc(), Course.code.asc(), StudyYear.id.asc())

    res = await db.execute(stmt)
    return [
        CourseYearDemandOut(
            food_item_id=fid,
            food_name=fname,
            course_id=cid,
            course_code=ccode,
            course_name=cname,
            study_year_id=syid,
            study_year_label=sylabel,
            wants_count=int(wc or 0),
            doesnt_want_count=int(dwc or 0),
        )
        for fid, fname, cid, ccode, cname, syid, sylabel, wc, dwc in res.all()
    ]
