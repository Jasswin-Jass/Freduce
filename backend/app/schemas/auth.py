from datetime import datetime
from pydantic import BaseModel, ConfigDict, EmailStr, Field


class CourseOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    code: str
    name: str
    active: bool = True
    created_at: datetime | None = None


class StudyYearOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    year_number: int
    label: str


class ProfileOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: str
    email: str | None = None
    full_name: str
    role: str
    roll_number: str | None = None
    barcode_value: str | None = None
    course_id: int | None = None
    study_year_id: int | None = None
    created_at: datetime | None = None
    updated_at: datetime | None = None
    courses: CourseOut | None = None
    study_years: StudyYearOut | None = None


class RegisterStudentRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=6, max_length=128)
    full_name: str = Field(min_length=2, max_length=160)
    roll_number: str = Field(min_length=4, max_length=32)
    course_id: int
    study_year_id: int
    barcode_value: str | None = None


class LoginRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=1, max_length=128)


class RefreshRequest(BaseModel):
    refresh_token: str = Field(min_length=16)


class AuthTokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    expires_in: int
    user: ProfileOut


class StudentMealHistoryEntry(BaseModel):
    meal_id: int
    meal_date: str
    meal_type: str
    menu_name: str
    declared_wants_any: bool
    declared_items: list[str]
    skipped_items: list[str]
    attended_verified: bool
    scan_status: str | None = None
    scanned_at: datetime | None = None
    outcome: str  # kept_promise, no_show, walk_in, skipped_both, pending


class StudentMealHistoryResponse(BaseModel):
    total_meals: int
    declared_yes_count: int
    attended_count: int
    no_show_count: int
    walk_in_count: int
    preference_accuracy_pct: float
    entries: list[StudentMealHistoryEntry]
