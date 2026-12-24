from datetime import datetime
from typing import Literal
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


class HostelOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    college_name: str
    hostel_name: str
    hostel_code: str
    total_enrolled_students: int
    default_safety_margin_pct: float
    timezone: str


class ProfileOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: str
    email: str | None = None
    full_name: str
    role: str
    hostel_id: int | None = None
    hostel_name: str | None = None
    college_name: str | None = None
    hostel_code: str | None = None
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
    hostel_id: int | None = None
    barcode_value: str | None = None


class RegisterHostelRequest(BaseModel):
    college_name: str = Field(min_length=2, max_length=200)
    hostel_name: str = Field(min_length=2, max_length=160)
    hostel_code: str = Field(min_length=2, max_length=32)
    total_enrolled_students: int = Field(default=800, gt=0, le=10000)
    default_safety_margin_pct: float = Field(default=0.05, ge=0.0, le=0.5)
    timezone: str = Field(default="Asia/Kolkata", min_length=2, max_length=64)
    full_name: str = Field(min_length=2, max_length=160)
    email: EmailStr
    password: str = Field(min_length=6, max_length=128)


class LoginRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=1, max_length=128)
    expected_role: Literal["student", "staff_admin"] | None = None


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
