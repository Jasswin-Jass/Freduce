from datetime import datetime
from pydantic import BaseModel, Field


class BarcodeScanRequest(BaseModel):
    meal_id: int
    barcode_value: str = Field(min_length=2, max_length=64)
    scan_source: str = Field(default="hid_scanner", pattern="^(hid_scanner|camera|manual)$")


class ScannedStudentInfo(BaseModel):
    user_id: str
    full_name: str
    roll_number: str | None = None
    course_code: str | None = None
    study_year_label: str | None = None


class BarcodeScanResponse(BaseModel):
    scan_id: int
    meal_id: int
    already_scanned: bool = False
    scan_status: str  # declared_yes_attended, declared_no_walkin, unannounced_walkin
    scan_source: str
    scanned_at: datetime
    student: ScannedStudentInfo
    declared_items: list[str] = []
    live_attendance_count: int
    message: str


class AttendanceScanEntry(BaseModel):
    id: int
    user_id: str
    full_name: str
    roll_number: str | None = None
    barcode_value: str
    scan_status: str
    scan_source: str
    scanned_at: datetime


class MealAttendanceSummary(BaseModel):
    meal_id: int
    meal_date: str
    meal_type: str
    menu_name: str
    total_enrolled_students: int
    declared_yes_students: int
    declared_no_students: int
    total_scanned: int
    declared_yes_attended: int
    declared_no_walkin: int
    unannounced_walkin: int
    no_show_count: int
    preference_accuracy_pct: float
    recent_scans: list[AttendanceScanEntry] = []
