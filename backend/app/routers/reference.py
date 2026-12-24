from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_current_user, require_admin, require_hostel_id
from app.database import get_db
from app.models.entities import (
    AcademicCalendarEvent,
    Course,
    FoodItem,
    Hostel,
    StudyYear,
    User,
)
from app.schemas.auth import CourseOut, HostelOut, StudyYearOut
from app.schemas.calendar import (
    CalendarEventCreate,
    CalendarEventOut,
    HostelSettingOut,
    HostelSettingUpdate,
)
from app.schemas.meal import FoodItemCreate, FoodItemOut
from app.services.forecasting_service import get_hostel_settings

router = APIRouter(tags=["Reference & Settings"])


@router.get("/hostels", response_model=list[HostelOut])
async def list_hostels(db: AsyncSession = Depends(get_db)):
    """Public list of registered college hostels (used on student registration)."""
    res = await db.execute(select(Hostel).order_by(Hostel.id.asc()))
    return list(res.scalars().all())


@router.get("/courses", response_model=list[CourseOut])
async def list_courses(db: AsyncSession = Depends(get_db)):
    res = await db.execute(
        select(Course).where(Course.active.is_(True)).order_by(Course.code.asc())
    )
    return list(res.scalars().all())


@router.get("/study-years", response_model=list[StudyYearOut])
async def list_study_years(db: AsyncSession = Depends(get_db)):
    res = await db.execute(select(StudyYear).order_by(StudyYear.year_number.asc()))
    return list(res.scalars().all())


@router.get("/food-items", response_model=list[FoodItemOut])
async def list_food_items(
    active_only: bool = True,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    stmt = select(FoodItem).order_by(FoodItem.name.asc())
    if active_only:
        stmt = stmt.where(FoodItem.active.is_(True))
    res = await db.execute(stmt)
    return list(res.scalars().all())


@router.post("/food-items", response_model=FoodItemOut, status_code=status.HTTP_201_CREATED)
async def create_food_item(
    payload: FoodItemCreate,
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    existing = await db.execute(select(FoodItem).where(FoodItem.name == payload.name.strip()))
    if existing.scalar_one_or_none():
        raise HTTPException(status_code=409, detail="A food item with this name already exists.")
    item = FoodItem(
        name=payload.name.strip(),
        category=payload.category.strip().lower(),
        default_portion_grams=payload.default_portion_grams,
        avg_cost_per_kg_inr=payload.avg_cost_per_kg_inr,
        water_liters_per_kg=payload.water_liters_per_kg,
        co2_kg_per_kg=payload.co2_kg_per_kg,
        is_veg=payload.is_veg,
    )
    db.add(item)
    await db.commit()
    await db.refresh(item)
    return item


@router.get("/calendar", response_model=list[CalendarEventOut])
async def list_calendar_events(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(AcademicCalendarEvent).order_by(AcademicCalendarEvent.event_date.asc())
    )
    return list(res.scalars().all())


@router.post("/calendar", response_model=CalendarEventOut, status_code=status.HTTP_201_CREATED)
async def upsert_calendar_event(
    payload: CalendarEventCreate,
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(AcademicCalendarEvent).where(
            AcademicCalendarEvent.event_date == payload.event_date
        )
    )
    ev = res.scalar_one_or_none()
    if ev is None:
        ev = AcademicCalendarEvent(
            event_date=payload.event_date,
            event_type=payload.event_type,
            name=payload.name.strip(),
            notes=payload.notes,
        )
        db.add(ev)
    else:
        ev.event_type = payload.event_type
        ev.name = payload.name.strip()
        ev.notes = payload.notes
    await db.commit()
    await db.refresh(ev)
    return ev


@router.delete("/calendar/{event_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_calendar_event(
    event_id: int,
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    ev = await db.get(AcademicCalendarEvent, event_id)
    if ev is None:
        raise HTTPException(status_code=404, detail="Calendar event not found.")
    await db.delete(ev)
    await db.commit()
    return None


@router.get("/settings/hostel", response_model=HostelSettingOut)
async def get_settings_endpoint(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    hostel_id = require_hostel_id(user)
    try:
        return await get_hostel_settings(db, hostel_id)
    except LookupError:
        raise HTTPException(status_code=404, detail="Hostel not found.")


@router.put("/settings/hostel", response_model=HostelSettingOut)
async def update_settings_endpoint(
    payload: HostelSettingUpdate,
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    hostel_id = require_hostel_id(admin)
    try:
        setting = await get_hostel_settings(db, hostel_id)
    except LookupError:
        raise HTTPException(status_code=404, detail="Hostel not found.")
    if payload.college_name is not None:
        setting.college_name = payload.college_name.strip()
    if payload.hostel_name is not None:
        setting.hostel_name = payload.hostel_name.strip()
    if payload.total_enrolled_students is not None:
        setting.total_enrolled_students = payload.total_enrolled_students
    if payload.default_safety_margin_pct is not None:
        setting.default_safety_margin_pct = payload.default_safety_margin_pct
    await db.commit()
    await db.refresh(setting)
    return setting
