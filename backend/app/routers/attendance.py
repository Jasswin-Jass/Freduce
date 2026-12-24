from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import require_admin, require_hostel_id
from app.database import get_db
from app.models.entities import (
    FoodResponse,
    Meal,
    MealAttendanceScan,
    MealItem,
    User,
)
from app.schemas.attendance import (
    AttendanceScanEntry,
    BarcodeScanRequest,
    BarcodeScanResponse,
    MealAttendanceSummary,
    ScannedStudentInfo,
)
from app.services.forecasting_service import get_hostel_settings

router = APIRouter(prefix="/attendance", tags=["Barcode Attendance Verification"])


@router.post("/scan", response_model=BarcodeScanResponse)
async def scan_student_barcode(
    payload: BarcodeScanRequest,
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    """Verify student meal attendance by college ID card barcode (mapped to roll_number)."""
    hostel_id = require_hostel_id(admin)
    meal = await db.get(Meal, payload.meal_id)
    if meal is None or meal.hostel_id != hostel_id:
        raise HTTPException(status_code=404, detail="Meal not found.")

    code = payload.barcode_value.strip().upper()
    user_res = await db.execute(
        select(User).where(
            (User.barcode_value == code) | (User.roll_number == code)
        )
    )
    student = user_res.scalar_one_or_none()
    if student is None:
        raise HTTPException(
            status_code=404,
            detail=f"No student found with ID barcode / roll number '{code}'.",
        )
    if student.hostel_id != hostel_id:
        raise HTTPException(
            status_code=403,
            detail=(
                f"Student {student.full_name} ({student.roll_number or code}) belongs to "
                f"another hostel and cannot be checked in here."
            ),
        )

    # Fetch declared dish choices for this student & meal
    meal_item_ids = [mi.id for mi in meal.meal_items]
    declared_items: list[str] = []
    responded_any = False
    if meal_item_ids:
        resp_res = await db.execute(
            select(FoodResponse).where(
                FoodResponse.meal_item_id.in_(meal_item_ids),
                FoodResponse.user_id == student.id,
            )
        )
        item_names = {
            mi.id: (mi.food_item.name if mi.food_item else "Dish")
            for mi in meal.meal_items
        }
        for r in resp_res.scalars().all():
            responded_any = True
            if r.wants_food:
                declared_items.append(item_names.get(r.meal_item_id, "Dish"))

    # Duplicate scan protection (unique meal_id + user_id)
    dup_res = await db.execute(
        select(MealAttendanceScan).where(
            MealAttendanceScan.meal_id == meal.id,
            MealAttendanceScan.user_id == student.id,
        )
    )
    existing_scan = dup_res.scalar_one_or_none()

    if existing_scan is not None:
        count_res = await db.execute(
            select(func.count(MealAttendanceScan.id)).where(
                MealAttendanceScan.meal_id == meal.id
            )
        )
        live_count = int(count_res.scalar() or 0)
        return BarcodeScanResponse(
            scan_id=existing_scan.id,
            meal_id=meal.id,
            already_scanned=True,
            scan_status=existing_scan.scan_status,
            scan_source=existing_scan.scan_source,
            scanned_at=existing_scan.scanned_at,
            student=ScannedStudentInfo(
                user_id=student.id,
                full_name=student.full_name,
                roll_number=student.roll_number,
                course_code=student.course.code if student.course else None,
                study_year_label=student.study_year.label if student.study_year else None,
            ),
            declared_items=declared_items,
            live_attendance_count=live_count,
            message=f"{student.full_name} ({student.roll_number}) is already checked in for this meal.",
        )

    # Determine declared-vs-actual status
    if declared_items:
        scan_status = "declared_yes_attended"
        msg = f"Verified! {student.full_name} pre-booked {len(declared_items)} item(s)."
    elif responded_any:
        scan_status = "declared_no_walkin"
        msg = f"Walk-in recorded: {student.full_name} had opted out earlier."
    else:
        scan_status = "unannounced_walkin"
        msg = f"Unannounced walk-in recorded: {student.full_name} had not responded."

    scan = MealAttendanceScan(
        meal_id=meal.id,
        user_id=student.id,
        barcode_value=code,
        scan_status=scan_status,
        scan_source=payload.scan_source,
        scanned_by=admin.id,
    )
    db.add(scan)
    await db.commit()
    await db.refresh(scan)

    count_res = await db.execute(
        select(func.count(MealAttendanceScan.id)).where(
            MealAttendanceScan.meal_id == meal.id
        )
    )
    live_count = int(count_res.scalar() or 0)

    return BarcodeScanResponse(
        scan_id=scan.id,
        meal_id=meal.id,
        already_scanned=False,
        scan_status=scan.scan_status,
        scan_source=scan.scan_source,
        scanned_at=scan.scanned_at,
        student=ScannedStudentInfo(
            user_id=student.id,
            full_name=student.full_name,
            roll_number=student.roll_number,
            course_code=student.course.code if student.course else None,
            study_year_label=student.study_year.label if student.study_year else None,
        ),
        declared_items=declared_items,
        live_attendance_count=live_count,
        message=msg,
    )


@router.get("/meals/{meal_id}", response_model=MealAttendanceSummary)
async def get_meal_attendance_summary(
    meal_id: int,
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    hostel_id = require_hostel_id(admin)
    meal = await db.get(Meal, meal_id)
    if meal is None or meal.hostel_id != hostel_id:
        raise HTTPException(status_code=404, detail="Meal not found.")

    setting = await get_hostel_settings(db, hostel_id)
    meal_item_ids = [mi.id for mi in meal.meal_items]

    per_user_wants: dict[str, bool] = {}
    if meal_item_ids:
        resp_res = await db.execute(
            select(FoodResponse.user_id, FoodResponse.wants_food).where(
                FoodResponse.meal_item_id.in_(meal_item_ids)
            )
        )
        for uid, wants in resp_res.all():
            per_user_wants[uid] = per_user_wants.get(uid, False) or bool(wants)

    declared_yes_users = {uid for uid, w in per_user_wants.items() if w}
    declared_no_users = {uid for uid, w in per_user_wants.items() if not w}

    scans_res = await db.execute(
        select(MealAttendanceScan)
        .where(MealAttendanceScan.meal_id == meal.id)
        .order_by(MealAttendanceScan.scanned_at.desc())
    )
    scans = list(scans_res.scalars().all())
    scanned_users = {s.user_id for s in scans}

    yes_attended = sum(1 for s in scans if s.scan_status == "declared_yes_attended")
    no_walkin = sum(1 for s in scans if s.scan_status == "declared_no_walkin")
    unannounced = sum(1 for s in scans if s.scan_status == "unannounced_walkin")
    no_show_count = len(declared_yes_users - scanned_users)

    # Preference accuracy: fraction of respondents whose actual attendance matched their declaration
    total_resp = len(per_user_wants)
    accurate = yes_attended + len(declared_no_users - scanned_users)
    accuracy_pct = round((accurate / total_resp) * 100.0, 1) if total_resp > 0 else 0.0

    recent_entries = [
        AttendanceScanEntry(
            id=s.id,
            user_id=s.user_id,
            full_name=s.user.full_name if s.user else "Student",
            roll_number=s.user.roll_number if s.user else None,
            barcode_value=s.barcode_value,
            scan_status=s.scan_status,
            scan_source=s.scan_source,
            scanned_at=s.scanned_at,
        )
        for s in scans[:25]
    ]

    return MealAttendanceSummary(
        meal_id=meal.id,
        meal_date=meal.meal_date.isoformat(),
        meal_type=meal.meal_type,
        menu_name=meal.menu_name,
        total_enrolled_students=setting.total_enrolled_students,
        declared_yes_students=len(declared_yes_users),
        declared_no_students=len(declared_no_users),
        total_scanned=len(scans),
        declared_yes_attended=yes_attended,
        declared_no_walkin=no_walkin,
        unannounced_walkin=unannounced,
        no_show_count=no_show_count,
        preference_accuracy_pct=accuracy_pct,
        recent_scans=recent_entries,
    )
