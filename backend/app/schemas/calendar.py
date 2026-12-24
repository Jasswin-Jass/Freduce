from datetime import date, datetime
from pydantic import BaseModel, ConfigDict, Field


class CalendarEventOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    event_date: date
    event_type: str
    name: str
    notes: str | None = None
    created_at: datetime | None = None


class CalendarEventCreate(BaseModel):
    event_date: date
    event_type: str = Field(
        pattern="^(holiday|exam_period|special_day|semester_break)$"
    )
    name: str = Field(min_length=2, max_length=160)
    notes: str | None = None


class HostelSettingOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    college_name: str | None = None
    hostel_name: str
    hostel_code: str | None = None
    total_enrolled_students: int
    default_safety_margin_pct: float
    timezone: str
    updated_at: datetime | None = None


class HostelSettingUpdate(BaseModel):
    college_name: str | None = None
    hostel_name: str | None = None
    total_enrolled_students: int | None = Field(default=None, gt=0, le=10000)
    default_safety_margin_pct: float | None = Field(default=None, ge=0.0, le=0.5)
