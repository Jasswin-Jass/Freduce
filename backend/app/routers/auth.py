from datetime import timedelta
import re
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.core.deps import get_current_user, require_hostel_id
from app.core.security import (
    create_access_token,
    create_refresh_token_pair,
    hash_password,
    hash_refresh_token,
    verify_password,
)
from app.core.timezone import ensure_utc, now_utc
from app.database import get_db
from app.models.entities import (
    Course,
    FoodResponse,
    Hostel,
    Meal,
    MealAttendanceScan,
    RefreshToken,
    StudyYear,
    User,
)
from app.schemas.auth import (
    AuthTokenResponse,
    LoginRequest,
    ProfileOut,
    RefreshRequest,
    RegisterHostelRequest,
    RegisterStudentRequest,
    StudentMealHistoryEntry,
    StudentMealHistoryResponse,
)

router = APIRouter(prefix="/auth", tags=["Auth & Student Profile"])

_HOSTEL_CODE_RE = re.compile(r"^[A-Z0-9][A-Z0-9_-]{1,31}$")


async def _load_user_with_relations(db: AsyncSession, user_id: str) -> User:
    res = await db.execute(
        select(User)
        .options(
            selectinload(User.hostel),
            selectinload(User.course),
            selectinload(User.study_year),
        )
        .where(User.id == user_id)
    )
    return res.scalar_one()


def serialize_profile(user: User) -> ProfileOut:
    hostel = user.hostel
    return ProfileOut(
        id=user.id,
        email=user.email,
        full_name=user.full_name,
        role=user.role,
        hostel_id=user.hostel_id,
        hostel_name=hostel.hostel_name if hostel else None,
        college_name=hostel.college_name if hostel else None,
        hostel_code=hostel.hostel_code if hostel else None,
        roll_number=user.roll_number,
        barcode_value=user.barcode_value or user.roll_number,
        course_id=user.course_id,
        study_year_id=user.study_year_id,
        created_at=user.created_at,
        updated_at=user.updated_at,
        courses=user.course,
        study_years=user.study_year,
    )


async def _issue_tokens(db: AsyncSession, user: User) -> AuthTokenResponse:
    access_token, expires_in = create_access_token(user.id, user.role)
    raw_refresh, refresh_hash, refresh_ttl = create_refresh_token_pair()
    db.add(
        RefreshToken(
            user_id=user.id,
            token_hash=refresh_hash,
            expires_at=now_utc() + timedelta(seconds=refresh_ttl),
        )
    )
    await db.commit()
    return AuthTokenResponse(
        access_token=access_token,
        refresh_token=raw_refresh,
        expires_in=expires_in,
        user=serialize_profile(user),
    )


@router.post("/register-hostel", response_model=AuthTokenResponse, status_code=status.HTTP_201_CREATED)
async def register_hostel(
    payload: RegisterHostelRequest,
    db: AsyncSession = Depends(get_db),
):
    """Atomically register a new Hostel and its dedicated staff_admin account."""
    email = payload.email.strip().lower()
    code = payload.hostel_code.strip().upper()
    college_name = payload.college_name.strip()
    hostel_name = payload.hostel_name.strip()
    full_name = payload.full_name.strip()
    tz = payload.timezone.strip() or "Asia/Kolkata"

    if not _HOSTEL_CODE_RE.match(code):
        raise HTTPException(
            status_code=400,
            detail=(
                "Hostel code must be 2–32 characters using letters, numbers, "
                "hyphens, or underscores (e.g. BLK-C)."
            ),
        )

    existing_email = await db.execute(select(User.id).where(User.email == email))
    if existing_email.scalar_one_or_none():
        raise HTTPException(status_code=409, detail="An account with this email already exists.")

    existing_code = await db.execute(select(Hostel.id).where(Hostel.hostel_code == code))
    if existing_code.scalar_one_or_none():
        raise HTTPException(
            status_code=409,
            detail=f"A hostel with code '{code}' already exists. Please choose a different code.",
        )

    hostel = Hostel(
        college_name=college_name,
        hostel_name=hostel_name,
        hostel_code=code,
        total_enrolled_students=payload.total_enrolled_students,
        default_safety_margin_pct=payload.default_safety_margin_pct,
        timezone=tz,
    )
    db.add(hostel)
    await db.flush()

    admin_user = User(
        email=email,
        password_hash=hash_password(payload.password),
        full_name=full_name,
        role="staff_admin",
        hostel_id=hostel.id,
        is_active=True,
    )
    db.add(admin_user)
    await db.flush()
    loaded = await _load_user_with_relations(db, admin_user.id)
    return await _issue_tokens(db, loaded)


@router.post("/register", response_model=AuthTokenResponse, status_code=status.HTTP_201_CREATED)
async def register_student(
    payload: RegisterStudentRequest,
    db: AsyncSession = Depends(get_db),
):
    email = payload.email.strip().lower()
    roll_no = payload.roll_number.strip().upper()
    barcode = (payload.barcode_value or roll_no).strip().upper()

    # Validate hostel (default to first hostel if omitted for backwards compat)
    if payload.hostel_id is not None:
        hostel = await db.get(Hostel, payload.hostel_id)
        if hostel is None:
            raise HTTPException(status_code=400, detail="Selected hostel does not exist.")
    else:
        first_res = await db.execute(select(Hostel).order_by(Hostel.id.asc()).limit(1))
        hostel = first_res.scalar_one_or_none()
        if hostel is None:
            raise HTTPException(
                status_code=400,
                detail="No hostel is registered yet. Please ask your hostel administrator to create one first.",
            )

    # Validate course & study year dynamically against DB (fixes hardcoded regex limitation!)
    course = await db.get(Course, payload.course_id)
    if course is None or not course.active:
        raise HTTPException(status_code=400, detail="Selected course does not exist or is inactive.")

    study_year = await db.get(StudyYear, payload.study_year_id)
    if study_year is None:
        raise HTTPException(status_code=400, detail="Selected study year does not exist.")

    roll_pattern = re.compile(rf"^[0-9]{{2}}{re.escape(course.code.upper())}[0-9]{{3}}$")
    if not roll_pattern.match(roll_no):
        raise HTTPException(
            status_code=400,
            detail=(
                f"Roll number must match 2 digits + {course.code.upper()} + 3 digits "
                f"(e.g. 25{course.code.upper()}539)."
            ),
        )

    existing_email = await db.execute(select(User.id).where(User.email == email))
    if existing_email.scalar_one_or_none():
        raise HTTPException(status_code=409, detail="An account with this email already exists.")

    existing_roll = await db.execute(
        select(User.id).where((User.roll_number == roll_no) | (User.barcode_value == barcode))
    )
    if existing_roll.scalar_one_or_none():
        raise HTTPException(
            status_code=409,
            detail="A profile with this roll number or ID barcode already exists.",
        )

    user = User(
        email=email,
        password_hash=hash_password(payload.password),
        full_name=payload.full_name.strip(),
        role="student",
        hostel_id=hostel.id,
        roll_number=roll_no,
        barcode_value=barcode,
        course_id=course.id,
        study_year_id=study_year.id,
    )
    db.add(user)
    await db.flush()
    loaded = await _load_user_with_relations(db, user.id)
    return await _issue_tokens(db, loaded)


@router.post("/login", response_model=AuthTokenResponse)
async def login(payload: LoginRequest, db: AsyncSession = Depends(get_db)):
    email = payload.email.strip().lower()
    res = await db.execute(
        select(User)
        .options(
            selectinload(User.hostel),
            selectinload(User.course),
            selectinload(User.study_year),
        )
        .where(User.email == email)
    )
    user = res.scalar_one_or_none()
    if user is None or not user.is_active or not verify_password(payload.password, user.password_hash):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Incorrect email or password. Please try again.",
        )
    if payload.expected_role is not None and user.role != payload.expected_role:
        if user.role == "staff_admin":
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="This is a Hostel / Admin account. Please switch to the Hostel / Admin Login tab to sign in.",
            )
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="This is a Student account. Please switch to the Student Login tab to sign in.",
        )
    return await _issue_tokens(db, user)


@router.post("/refresh", response_model=AuthTokenResponse)
async def refresh_tokens(payload: RefreshRequest, db: AsyncSession = Depends(get_db)):
    token_hash = hash_refresh_token(payload.refresh_token)
    res = await db.execute(select(RefreshToken).where(RefreshToken.token_hash == token_hash))
    stored = res.scalar_one_or_none()
    if stored is None or stored.revoked_at is not None or ensure_utc(stored.expires_at) <= now_utc():  # type: ignore[operator]
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Refresh token is invalid or expired. Please log in again.",
        )

    user_res = await db.execute(
        select(User)
        .options(
            selectinload(User.hostel),
            selectinload(User.course),
            selectinload(User.study_year),
        )
        .where(User.id == stored.user_id)
    )
    user = user_res.scalar_one_or_none()
    if user is None or not user.is_active:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Account unavailable.")

    # Rotate refresh token
    stored.revoked_at = now_utc()
    return await _issue_tokens(db, user)


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
async def logout(
    payload: RefreshRequest | None = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if payload and payload.refresh_token:
        token_hash = hash_refresh_token(payload.refresh_token)
        res = await db.execute(
            select(RefreshToken).where(
                RefreshToken.token_hash == token_hash, RefreshToken.user_id == user.id
            )
        )
        stored = res.scalar_one_or_none()
        if stored is not None and stored.revoked_at is None:
            stored.revoked_at = now_utc()
            await db.commit()
    return None


@router.get("/me", response_model=ProfileOut)
async def get_me(user: User = Depends(get_current_user)):
    return serialize_profile(user)


@router.get("/me/history", response_model=StudentMealHistoryResponse)
async def get_my_meal_history(
    limit: int = 40,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Declared preferences vs barcode-verified actual attendance for this student."""
    hostel_id = require_hostel_id(user)
    # Fetch recent meals scoped strictly to the student's hostel
    meals_res = await db.execute(
        select(Meal)
        .where(Meal.hostel_id == hostel_id)
        .order_by(Meal.meal_date.desc(), Meal.id.desc())
        .limit(max(1, min(limit, 100)))
    )
    meals = list(meals_res.scalars().all())
    if not meals:
        return StudentMealHistoryResponse(
            total_meals=0,
            declared_yes_count=0,
            attended_count=0,
            no_show_count=0,
            walk_in_count=0,
            preference_accuracy_pct=0.0,
            entries=[],
        )

    meal_ids = [m.id for m in meals]
    scans_res = await db.execute(
        select(MealAttendanceScan).where(
            MealAttendanceScan.user_id == user.id,
            MealAttendanceScan.meal_id.in_(meal_ids),
        )
    )
    scans_by_meal = {s.meal_id: s for s in scans_res.scalars().all()}

    item_ids = [mi.id for m in meals for mi in m.meal_items]
    resp_by_item: dict[int, bool] = {}
    if item_ids:
        resp_res = await db.execute(
            select(FoodResponse).where(
                FoodResponse.user_id == user.id,
                FoodResponse.meal_item_id.in_(item_ids),
            )
        )
        for r in resp_res.scalars().all():
            resp_by_item[r.meal_item_id] = bool(r.wants_food)

    entries: list[StudentMealHistoryEntry] = []
    declared_yes_total = 0
    attended_total = 0
    no_show_total = 0
    walk_in_total = 0
    accurate_count = 0
    evaluated_count = 0

    for m in meals:
        declared_items: list[str] = []
        skipped_items: list[str] = []
        responded_any = False
        for mi in m.meal_items:
            if mi.id in resp_by_item:
                responded_any = True
                if resp_by_item[mi.id]:
                    declared_items.append(mi.food_item.name if mi.food_item else "Dish")
                else:
                    skipped_items.append(mi.food_item.name if mi.food_item else "Dish")

        declared_yes = len(declared_items) > 0
        scan = scans_by_meal.get(m.id)
        attended = scan is not None
        has_closed = m.waste_log is not None or attended

        if declared_yes:
            declared_yes_total += 1
        if attended:
            attended_total += 1

        if attended and declared_yes:
            outcome = "kept_promise"
            accurate_count += 1
            evaluated_count += 1
        elif attended and not declared_yes:
            outcome = "walk_in"
            walk_in_total += 1
            if responded_any:
                evaluated_count += 1
        elif not attended and declared_yes and m.waste_log is not None:
            outcome = "no_show"
            no_show_total += 1
            evaluated_count += 1
        elif not attended and responded_any and not declared_yes and m.waste_log is not None:
            outcome = "skipped_both"
            accurate_count += 1
            evaluated_count += 1
        else:
            outcome = "pending" if not has_closed else "skipped_both"

        entries.append(
            StudentMealHistoryEntry(
                meal_id=m.id,
                meal_date=m.meal_date.isoformat(),
                meal_type=m.meal_type,
                menu_name=m.menu_name,
                declared_wants_any=declared_yes,
                declared_items=declared_items,
                skipped_items=skipped_items,
                attended_verified=attended,
                scan_status=scan.scan_status if scan else None,
                scanned_at=scan.scanned_at if scan else None,
                outcome=outcome,
            )
        )

    accuracy_pct = (
        round((accurate_count / evaluated_count) * 100.0, 1) if evaluated_count > 0 else 100.0
    )
    return StudentMealHistoryResponse(
        total_meals=len(entries),
        declared_yes_count=declared_yes_total,
        attended_count=attended_total,
        no_show_count=no_show_total,
        walk_in_count=walk_in_total,
        preference_accuracy_pct=accuracy_pct,
        entries=entries,
    )
