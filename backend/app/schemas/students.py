from datetime import datetime
from pydantic import BaseModel, ConfigDict, EmailStr, Field


class AdminCreateStudentRequest(BaseModel):
    full_name: str = Field(min_length=2, max_length=160)
    email: EmailStr
    password: str = Field(min_length=6, max_length=128)
    roll_number: str = Field(min_length=4, max_length=32)
    course_id: int
    study_year_id: int
    barcode_value: str | None = Field(default=None, max_length=64)


class AdminStudentOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: str
    email: str | None = None
    full_name: str
    roll_number: str | None = None
    barcode_value: str | None = None
    course_id: int | None = None
    course_code: str | None = None
    course_name: str | None = None
    study_year_id: int | None = None
    study_year_label: str | None = None
    is_active: bool = True
    created_at: datetime | None = None


class BulkImportRowError(BaseModel):
    row_number: int
    email: str | None = None
    roll_number: str | None = None
    message: str


class BulkImportResponse(BaseModel):
    total_rows: int
    created_count: int
    failed_count: int
    created: list[AdminStudentOut]
    errors: list[BulkImportRowError]
