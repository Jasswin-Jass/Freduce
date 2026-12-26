import io
import re
from typing import Any

from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile, status
from fastapi.responses import StreamingResponse
from openpyxl import Workbook, load_workbook
from openpyxl.styles import Font, PatternFill
from pydantic import EmailStr, TypeAdapter, ValidationError
from sqlalchemy import or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.core.deps import require_admin, require_hostel_id
from app.core.security import hash_password
from app.database import get_db
from app.models.entities import Course, StudyYear, User
from app.schemas.students import (
    AdminCreateStudentRequest,
    AdminStudentOut,
    BulkImportResponse,
    BulkImportRowError,
)

router = APIRouter(prefix="/admin/students", tags=["Admin Student Management"])

_EMAIL_ADAPTER = TypeAdapter(EmailStr)
_MAX_UPLOAD_BYTES = 5 * 1024 * 1024  # 5 MB
_MAX_IMPORT_ROWS = 2000

_HEADER_ALIASES: dict[str, str] = {
    "full_name": "full_name",
    "name": "full_name",
    "student_name": "full_name",
    "email": "email",
    "mail": "email",
    "e_mail": "email",
    "email_id": "email",
    "email_address": "email",
    "college_email": "email",
    "password": "password",
    "pass": "password",
    "pwd": "password",
    "roll_number": "roll_number",
    "roll_no": "roll_number",
    "roll": "roll_number",
    "reg_no": "roll_number",
    "register_number": "roll_number",
    "registration_number": "roll_number",
    "course_code": "course_code",
    "course": "course_code",
    "dept": "course_code",
    "department": "course_code",
    "branch": "course_code",
    "study_year": "study_year",
    "year": "study_year",
    "year_number": "study_year",
    "study_year_number": "study_year",
    "barcode_value": "barcode_value",
    "barcode": "barcode_value",
    "id_barcode": "barcode_value",
}

_REQUIRED_COLUMNS = (
    "full_name",
    "email",
    "password",
    "roll_number",
    "course_code",
    "study_year",
)

_YEAR_WORD_MAP = {
    "1": 1,
    "1ST": 1,
    "FIRST": 1,
    "I": 1,
    "2": 2,
    "2ND": 2,
    "SECOND": 2,
    "II": 2,
    "3": 3,
    "3RD": 3,
    "THIRD": 3,
    "III": 3,
    "4": 4,
    "4TH": 4,
    "FOURTH": 4,
    "IV": 4,
}


def _normalize_header(raw: Any) -> str:
    if raw is None:
        return ""
    cleaned = str(raw).strip().lower()
    cleaned = re.sub(r"[^a-z0-9]+", "_", cleaned).strip("_")
    return _HEADER_ALIASES.get(cleaned, cleaned)


def _cell_to_str(value: Any) -> str:
    if value is None:
        return ""
    if isinstance(value, float) and value.is_integer():
        return str(int(value))
    return str(value).strip()


def _parse_year_number(raw: Any) -> int | None:
    text = _cell_to_str(raw).upper()
    if not text:
        return None
    if text in _YEAR_WORD_MAP:
        return _YEAR_WORD_MAP[text]
    m = re.search(r"\b([1-4])(?:ST|ND|RD|TH)?\b", text)
    if m:
        return int(m.group(1))
    m_roman = re.search(r"\b(IV|III|II|I)\b", text)
    if m_roman:
        return _YEAR_WORD_MAP[m_roman.group(1)]
    return None


def _serialize_student(user: User) -> AdminStudentOut:
    return AdminStudentOut(
        id=user.id,
        email=user.email,
        full_name=user.full_name,
        roll_number=user.roll_number,
        barcode_value=user.barcode_value or user.roll_number,
        course_id=user.course_id,
        course_code=user.course.code if user.course else None,
        course_name=user.course.name if user.course else None,
        study_year_id=user.study_year_id,
        study_year_label=user.study_year.label if user.study_year else None,
        is_active=bool(user.is_active),
        created_at=user.created_at,
    )


def _validate_roll_format(roll_no: str, course_code: str) -> str | None:
    pattern = re.compile(rf"^[0-9]{{2}}{re.escape(course_code.upper())}[0-9]{{3}}$")
    if not pattern.match(roll_no):
        return (
            f"Roll number '{roll_no}' must match 2 digits + {course_code.upper()} + 3 digits "
            f"(e.g. 25{course_code.upper()}539)."
        )
    return None


@router.get("", response_model=list[AdminStudentOut])
async def list_hostel_students(
    search: str | None = Query(default=None, max_length=120),
    limit: int = Query(default=200, ge=1, le=1000),
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    """List student accounts belonging to the logged-in admin's hostel."""
    hostel_id = require_hostel_id(admin)
    stmt = (
        select(User)
        .options(selectinload(User.course), selectinload(User.study_year))
        .where(User.hostel_id == hostel_id, User.role == "student")
    )
    if search and search.strip():
        q = f"%{search.strip()}%"
        stmt = stmt.where(
            or_(
                User.full_name.ilike(q),
                User.email.ilike(q),
                User.roll_number.ilike(q),
                User.barcode_value.ilike(q),
            )
        )
    stmt = stmt.order_by(User.roll_number.asc(), User.full_name.asc()).limit(limit)
    res = await db.execute(stmt)
    return [_serialize_student(u) for u in res.scalars().all()]


@router.post("", response_model=AdminStudentOut, status_code=status.HTTP_201_CREATED)
async def create_student_account(
    payload: AdminCreateStudentRequest,
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    """Create a single student login scoped strictly to the admin's hostel."""
    hostel_id = require_hostel_id(admin)
    email = payload.email.strip().lower()
    roll_no = payload.roll_number.strip().upper()
    barcode = (payload.barcode_value or roll_no).strip().upper()

    course = await db.get(Course, payload.course_id)
    if course is None or not course.active:
        raise HTTPException(status_code=400, detail="Selected course does not exist or is inactive.")

    study_year = await db.get(StudyYear, payload.study_year_id)
    if study_year is None:
        raise HTTPException(status_code=400, detail="Selected study year does not exist.")

    roll_err = _validate_roll_format(roll_no, course.code)
    if roll_err:
        raise HTTPException(status_code=400, detail=roll_err)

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
        hostel_id=hostel_id,
        roll_number=roll_no,
        barcode_value=barcode,
        course_id=course.id,
        study_year_id=study_year.id,
        is_active=True,
    )
    db.add(user)
    await db.commit()

    reloaded = await db.execute(
        select(User)
        .options(selectinload(User.course), selectinload(User.study_year))
        .where(User.id == user.id)
    )
    return _serialize_student(reloaded.scalar_one())


@router.get("/template")
async def download_students_excel_template(
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    """Download a ready-to-fill .xlsx Excel template for bulk student account creation."""
    require_hostel_id(admin)
    courses_res = await db.execute(
        select(Course).where(Course.active.is_(True)).order_by(Course.code.asc())
    )
    courses = list(courses_res.scalars().all())
    years_res = await db.execute(select(StudyYear).order_by(StudyYear.year_number.asc()))
    years = list(years_res.scalars().all())

    wb = Workbook()
    ws = wb.active
    ws.title = "Students"

    headers = [
        "full_name",
        "email",
        "password",
        "roll_number",
        "course_code",
        "study_year",
        "barcode_value",
    ]
    ws.append(headers)

    header_fill = PatternFill(start_color="1B4332", end_color="1B4332", fill_type="solid")
    header_font = Font(color="FFFFFF", bold=True)
    for col_idx in range(1, len(headers) + 1):
        cell = ws.cell(row=1, column=col_idx)
        cell.fill = header_fill
        cell.font = header_font

    sample_course_1 = courses[0].code if courses else "CSE"
    sample_course_2 = courses[1].code if len(courses) > 1 else sample_course_1
    ws.append([
        "Ananya Subramanian",
        f"25{sample_course_1.lower()}901@college.edu",
        "ChangeMe@123",
        f"25{sample_course_1.upper()}901",
        sample_course_1.upper(),
        1,
        f"25{sample_course_1.upper()}901",
    ])
    ws.append([
        "Karthik Rajendran",
        f"24{sample_course_2.lower()}902@college.edu",
        "ChangeMe@123",
        f"24{sample_course_2.upper()}902",
        sample_course_2.upper(),
        2,
        "",
    ])

    widths = [24, 30, 18, 16, 14, 12, 18]
    for idx, width in enumerate(widths, start=1):
        ws.column_dimensions[chr(64 + idx)].width = width

    guide = wb.create_sheet("Instructions")
    guide.append(["Column", "Required", "Notes"])
    for col_idx in range(1, 4):
        cell = guide.cell(row=1, column=col_idx)
        cell.fill = header_fill
        cell.font = header_font
    guide.append(["full_name", "Yes", "Student's full name (2 to 160 characters)."])
    guide.append(["email", "Yes", "Unique college email used to log in."])
    guide.append(["password", "Yes", "Initial login password (minimum 6 characters)."])
    guide.append([
        "roll_number",
        "Yes",
        "Unique roll number matching 2 digits + course_code + 3 digits (e.g. 25CSE901).",
    ])
    valid_codes = ", ".join(c.code for c in courses) if courses else "BCM, BDS, BCT, BIT, CSE, ECE"
    guide.append(["course_code", "Yes", f"Valid active codes: {valid_codes}."])
    valid_years = ", ".join(f"{y.year_number} ({y.label})" for y in years) if years else "1, 2, 3, 4"
    guide.append(["study_year", "Yes", f"Valid values: {valid_years}."])
    guide.append([
        "barcode_value",
        "No",
        "Optional ID card barcode. Leave blank to default to roll_number.",
    ])
    guide.append([])
    guide.append(["Tip", "Info", "Replace or delete the 2 sample rows on the Students sheet before uploading."])
    guide.column_dimensions["A"].width = 18
    guide.column_dimensions["B"].width = 10
    guide.column_dimensions["C"].width = 72

    stream = io.BytesIO()
    wb.save(stream)
    wb.close()
    stream.seek(0)

    return StreamingResponse(
        stream,
        media_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        headers={
            "Content-Disposition": 'attachment; filename="freduce_students_template.xlsx"',
        },
    )


@router.post("/import", response_model=BulkImportResponse)
async def import_students_from_excel(
    file: UploadFile = File(...),
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    """Bulk-create student logins in the admin's hostel from an uploaded .xlsx Excel file."""
    hostel_id = require_hostel_id(admin)
    filename = (file.filename or "").strip()
    if not filename.lower().endswith(".xlsx"):
        raise HTTPException(
            status_code=400,
            detail="Please upload a valid Excel (.xlsx) file.",
        )

    raw_bytes = await file.read(_MAX_UPLOAD_BYTES + 1)
    if len(raw_bytes) > _MAX_UPLOAD_BYTES:
        raise HTTPException(
            status_code=400,
            detail="Excel file is too large. Please keep uploads under 5 MB.",
        )
    if not raw_bytes:
        raise HTTPException(status_code=400, detail="Uploaded Excel file is empty.")

    try:
        wb = load_workbook(io.BytesIO(raw_bytes), read_only=True, data_only=True)
    except Exception:
        raise HTTPException(
            status_code=400,
            detail="Could not read this Excel file. Make sure it is a valid .xlsx workbook.",
        )

    try:
        ws = wb.active
        if ws is None:
            raise HTTPException(status_code=400, detail="Excel workbook contains no sheets.")

        rows_iter = ws.iter_rows(values_only=True)
        header_row = next(rows_iter, None)
        if not header_row:
            raise HTTPException(status_code=400, detail="Excel sheet is empty.")

        col_index: dict[str, int] = {}
        for idx, cell in enumerate(header_row):
            key = _normalize_header(cell)
            if key and key not in col_index:
                col_index[key] = idx

        missing = [c for c in _REQUIRED_COLUMNS if c not in col_index]
        if missing:
            raise HTTPException(
                status_code=400,
                detail=(
                    f"Missing required column(s): {', '.join(missing)}. "
                    "Download the sample Excel template to match the expected columns."
                ),
            )

        # Load reference lookup tables and existing uniqueness sets in bulk
        courses_res = await db.execute(select(Course).where(Course.active.is_(True)))
        courses_by_code = {c.code.upper(): c for c in courses_res.scalars().all()}
        years_res = await db.execute(select(StudyYear))
        years_by_num = {y.year_number: y for y in years_res.scalars().all()}

        existing_res = await db.execute(select(User.email, User.roll_number, User.barcode_value))
        seen_emails: set[str] = set()
        seen_rolls: set[str] = set()
        seen_barcodes: set[str] = set()
        for ex_email, ex_roll, ex_barcode in existing_res.all():
            if ex_email:
                seen_emails.add(ex_email.strip().lower())
            if ex_roll:
                seen_rolls.add(ex_roll.strip().upper())
            if ex_barcode:
                seen_barcodes.add(ex_barcode.strip().upper())

        def _get(row: tuple[Any, ...], key: str) -> Any:
            idx = col_index.get(key)
            if idx is None or idx >= len(row):
                return None
            return row[idx]

        to_create: list[User] = []
        errors: list[BulkImportRowError] = []
        total_rows = 0

        for excel_row_num, row in enumerate(rows_iter, start=2):
            if row is None or all(_cell_to_str(c) == "" for c in row):
                continue

            total_rows += 1
            if total_rows > _MAX_IMPORT_ROWS:
                raise HTTPException(
                    status_code=400,
                    detail=f"Too many rows. Please upload at most {_MAX_IMPORT_ROWS} students at a time.",
                )

            full_name = _cell_to_str(_get(row, "full_name"))
            raw_email = _cell_to_str(_get(row, "email")).lower()
            password = _cell_to_str(_get(row, "password"))
            roll_no = _cell_to_str(_get(row, "roll_number")).upper()
            course_code = _cell_to_str(_get(row, "course_code")).upper()
            year_num = _parse_year_number(_get(row, "study_year"))
            barcode = _cell_to_str(_get(row, "barcode_value")).upper() or roll_no

            row_errs: list[str] = []

            if len(full_name) < 2 or len(full_name) > 160:
                row_errs.append("Full name must be 2–160 characters.")

            if not raw_email:
                row_errs.append("Email is required.")
            else:
                try:
                    raw_email = str(_EMAIL_ADAPTER.validate_python(raw_email)).lower()
                except ValidationError:
                    row_errs.append(f"Email '{raw_email}' is not valid.")

            if len(password) < 6 or len(password) > 128:
                row_errs.append("Password must be 6–128 characters.")

            course = courses_by_code.get(course_code)
            if not course_code:
                row_errs.append("Course code is required.")
            elif course is None:
                valid_list = ", ".join(sorted(courses_by_code.keys()))
                row_errs.append(f"Unknown course code '{course_code}' (valid: {valid_list}).")

            study_year = years_by_num.get(year_num) if year_num is not None else None
            if study_year is None:
                row_errs.append("Study year must be 1, 2, 3, or 4.")

            if not roll_no:
                row_errs.append("Roll number is required.")
            elif course is not None:
                r_err = _validate_roll_format(roll_no, course.code)
                if r_err:
                    row_errs.append(r_err)

            if raw_email and raw_email in seen_emails:
                row_errs.append(f"Email '{raw_email}' already exists or is duplicated.")
            if roll_no and roll_no in seen_rolls:
                row_errs.append(f"Roll number '{roll_no}' already exists or is duplicated.")
            if barcode and barcode in seen_barcodes:
                row_errs.append(f"Barcode '{barcode}' already exists or is duplicated.")

            if row_errs:
                errors.append(
                    BulkImportRowError(
                        row_number=excel_row_num,
                        email=raw_email or None,
                        roll_number=roll_no or None,
                        message=" ".join(row_errs),
                    )
                )
                continue

            seen_emails.add(raw_email)
            seen_rolls.add(roll_no)
            seen_barcodes.add(barcode)

            to_create.append(
                User(
                    email=raw_email,
                    password_hash=hash_password(password),
                    full_name=full_name,
                    role="student",
                    hostel_id=hostel_id,
                    roll_number=roll_no,
                    barcode_value=barcode,
                    course_id=course.id,  # type: ignore[union-attr]
                    study_year_id=study_year.id,  # type: ignore[union-attr]
                    is_active=True,
                )
            )
    finally:
        wb.close()

    if total_rows == 0:
        raise HTTPException(
            status_code=400,
            detail="No student rows found below the header row.",
        )

    created_out: list[AdminStudentOut] = []
    if to_create:
        db.add_all(to_create)
        try:
            await db.commit()
        except IntegrityError:
            await db.rollback()
            raise HTTPException(
                status_code=409,
                detail="One or more student accounts conflicted with existing records. Please retry the upload.",
            )

        created_ids = [u.id for u in to_create]
        reloaded_res = await db.execute(
            select(User)
            .options(selectinload(User.course), selectinload(User.study_year))
            .where(User.id.in_(created_ids))
            .order_by(User.roll_number.asc())
        )
        created_out = [_serialize_student(u) for u in reloaded_res.scalars().all()]

    return BulkImportResponse(
        total_rows=total_rows,
        created_count=len(created_out),
        failed_count=len(errors),
        created=created_out,
        errors=errors,
    )
