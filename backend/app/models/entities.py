import uuid
from datetime import date, datetime
from sqlalchemy import (
    Boolean,
    CheckConstraint,
    Date,
    DateTime,
    Float,
    ForeignKey,
    Index,
    Integer,
    JSON,
    SmallInteger,
    String,
    Text,
    UniqueConstraint,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship
from app.core.timezone import now_utc
from app.database import Base


class Course(Base):
    __tablename__ = "courses"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    code: Mapped[str] = mapped_column(String(16), unique=True, nullable=False, index=True)
    name: Mapped[str] = mapped_column(String(120), nullable=False)
    active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=now_utc, nullable=False
    )


class StudyYear(Base):
    __tablename__ = "study_years"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    year_number: Mapped[int] = mapped_column(SmallInteger, unique=True, nullable=False)
    label: Mapped[str] = mapped_column(String(32), nullable=False)


class Hostel(Base):
    __tablename__ = "hostels"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    college_name: Mapped[str] = mapped_column(String(200), nullable=False)
    hostel_name: Mapped[str] = mapped_column(String(160), nullable=False)
    hostel_code: Mapped[str] = mapped_column(
        String(32), unique=True, nullable=False, index=True
    )
    total_enrolled_students: Mapped[int] = mapped_column(Integer, default=800, nullable=False)
    default_safety_margin_pct: Mapped[float] = mapped_column(Float, default=0.05, nullable=False)
    timezone: Mapped[str] = mapped_column(String(64), default="Asia/Kolkata", nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=now_utc, nullable=False
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=now_utc, onupdate=now_utc, nullable=False
    )


class User(Base):
    __tablename__ = "users"
    __table_args__ = (
        CheckConstraint("role IN ('student', 'staff_admin')", name="ck_users_role"),
    )

    id: Mapped[str] = mapped_column(
        String(36), primary_key=True, default=lambda: str(uuid.uuid4())
    )
    email: Mapped[str] = mapped_column(String(255), unique=True, nullable=False, index=True)
    password_hash: Mapped[str] = mapped_column(String(255), nullable=False)
    full_name: Mapped[str] = mapped_column(String(160), nullable=False)
    role: Mapped[str] = mapped_column(String(24), default="student", nullable=False, index=True)
    hostel_id: Mapped[int | None] = mapped_column(
        Integer, ForeignKey("hostels.id", ondelete="SET NULL"), nullable=True, index=True
    )
    roll_number: Mapped[str | None] = mapped_column(
        String(32), unique=True, nullable=True, index=True
    )
    barcode_value: Mapped[str | None] = mapped_column(
        String(64), unique=True, nullable=True, index=True
    )
    course_id: Mapped[int | None] = mapped_column(
        Integer, ForeignKey("courses.id", ondelete="SET NULL"), nullable=True
    )
    study_year_id: Mapped[int | None] = mapped_column(
        Integer, ForeignKey("study_years.id", ondelete="SET NULL"), nullable=True
    )
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=now_utc, nullable=False
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=now_utc, onupdate=now_utc, nullable=False
    )

    hostel: Mapped[Hostel | None] = relationship("Hostel", lazy="selectin")
    course: Mapped[Course | None] = relationship("Course", lazy="selectin")
    study_year: Mapped[StudyYear | None] = relationship("StudyYear", lazy="selectin")


class RefreshToken(Base):
    __tablename__ = "refresh_tokens"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    token_hash: Mapped[str] = mapped_column(String(64), unique=True, nullable=False, index=True)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=now_utc, nullable=False
    )


class HostelSetting(Base):
    __tablename__ = "hostel_settings"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, default=1)
    hostel_name: Mapped[str] = mapped_column(String(160), nullable=False)
    total_enrolled_students: Mapped[int] = mapped_column(Integer, default=800, nullable=False)
    default_safety_margin_pct: Mapped[float] = mapped_column(Float, default=0.05, nullable=False)
    timezone: Mapped[str] = mapped_column(String(64), default="Asia/Kolkata", nullable=False)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=now_utc, onupdate=now_utc, nullable=False
    )


class AcademicCalendarEvent(Base):
    __tablename__ = "academic_calendar"
    __table_args__ = (
        CheckConstraint(
            "event_type IN ('holiday', 'exam_period', 'special_day', 'semester_break')",
            name="ck_calendar_event_type",
        ),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    event_date: Mapped[date] = mapped_column(Date, unique=True, nullable=False, index=True)
    event_type: Mapped[str] = mapped_column(String(32), nullable=False)
    name: Mapped[str] = mapped_column(String(160), nullable=False)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=now_utc, nullable=False
    )


class FoodItem(Base):
    __tablename__ = "food_items"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    name: Mapped[str] = mapped_column(String(120), unique=True, nullable=False, index=True)
    category: Mapped[str] = mapped_column(String(40), default="curry", nullable=False)
    default_portion_grams: Mapped[int] = mapped_column(Integer, default=150, nullable=False)
    avg_cost_per_kg_inr: Mapped[float] = mapped_column(Float, default=120.0, nullable=False)
    water_liters_per_kg: Mapped[float] = mapped_column(Float, default=1800.0, nullable=False)
    co2_kg_per_kg: Mapped[float] = mapped_column(Float, default=2.5, nullable=False)
    is_veg: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=now_utc, nullable=False
    )


class Meal(Base):
    __tablename__ = "meals"
    __table_args__ = (
        UniqueConstraint("hostel_id", "meal_date", "meal_type", name="uq_meals_hostel_date_type"),
        CheckConstraint(
            "meal_type IN ('breakfast', 'lunch', 'dinner')",
            name="ck_meals_type",
        ),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    hostel_id: Mapped[int | None] = mapped_column(
        Integer, ForeignKey("hostels.id", ondelete="CASCADE"), nullable=True, index=True
    )
    meal_date: Mapped[date] = mapped_column(Date, nullable=False, index=True)
    meal_type: Mapped[str] = mapped_column(String(24), nullable=False)
    menu_name: Mapped[str] = mapped_column(String(240), nullable=False)
    average_portion_grams: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    response_deadline: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    is_special_menu: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=now_utc, nullable=False
    )

    meal_items: Mapped[list["MealItem"]] = relationship(
        "MealItem",
        back_populates="meal",
        cascade="all, delete-orphan",
        lazy="selectin",
        order_by="MealItem.id",
    )
    waste_log: Mapped["WasteLog | None"] = relationship(
        "WasteLog",
        back_populates="meal",
        uselist=False,
        lazy="selectin",
    )


class MealItem(Base):
    __tablename__ = "meal_items"
    __table_args__ = (
        UniqueConstraint("meal_id", "food_item_id", name="uq_meal_items_meal_food"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    meal_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("meals.id", ondelete="CASCADE"), nullable=False, index=True
    )
    food_item_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("food_items.id", ondelete="RESTRICT"), nullable=False
    )
    portion_grams: Mapped[int] = mapped_column(Integer, default=150, nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=now_utc, nullable=False
    )

    meal: Mapped[Meal] = relationship("Meal", back_populates="meal_items")
    food_item: Mapped[FoodItem] = relationship("FoodItem", lazy="selectin")


class FoodResponse(Base):
    __tablename__ = "food_responses"
    __table_args__ = (
        UniqueConstraint("meal_item_id", "user_id", name="uq_food_responses_item_user"),
        Index("ix_food_responses_user_item", "user_id", "meal_item_id"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    meal_item_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("meal_items.id", ondelete="CASCADE"), nullable=False, index=True
    )
    user_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    wants_food: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    responded_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=now_utc, nullable=False
    )


class MealAttendanceScan(Base):
    __tablename__ = "meal_attendance_scans"
    __table_args__ = (
        UniqueConstraint("meal_id", "user_id", name="uq_attendance_meal_user"),
        CheckConstraint(
            "scan_status IN ('declared_yes_attended', 'declared_no_walkin', 'unannounced_walkin')",
            name="ck_attendance_scan_status",
        ),
        CheckConstraint(
            "scan_source IN ('hid_scanner', 'camera', 'manual')",
            name="ck_attendance_scan_source",
        ),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    meal_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("meals.id", ondelete="CASCADE"), nullable=False, index=True
    )
    user_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    barcode_value: Mapped[str] = mapped_column(String(64), nullable=False)
    scan_status: Mapped[str] = mapped_column(String(32), nullable=False)
    scan_source: Mapped[str] = mapped_column(String(24), default="hid_scanner", nullable=False)
    scanned_by: Mapped[str | None] = mapped_column(
        String(36), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    scanned_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=now_utc, nullable=False
    )

    user: Mapped[User] = relationship("User", foreign_keys=[user_id], lazy="selectin")


class WasteLog(Base):
    __tablename__ = "waste_logs"
    __table_args__ = (
        CheckConstraint("prepared_portions >= 0", name="ck_waste_prepared_nonneg"),
        CheckConstraint("served_portions >= 0", name="ck_waste_served_nonneg"),
        CheckConstraint("wasted_portions >= 0", name="ck_waste_wasted_nonneg"),
        CheckConstraint(
            "served_portions + wasted_portions <= prepared_portions + 0.001",
            name="ck_waste_balance",
        ),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    meal_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("meals.id", ondelete="CASCADE"), unique=True, nullable=False, index=True
    )
    prepared_portions: Mapped[float] = mapped_column(Float, nullable=False)
    served_portions: Mapped[float] = mapped_column(Float, nullable=False)
    wasted_portions: Mapped[float] = mapped_column(Float, nullable=False)
    prepared_kg: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    consumed_kg: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    wasted_kg: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    actual_attendance_count: Mapped[int | None] = mapped_column(Integer, nullable=True)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    logged_by: Mapped[str | None] = mapped_column(
        String(36), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=now_utc, nullable=False
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=now_utc, onupdate=now_utc, nullable=False
    )

    meal: Mapped[Meal] = relationship("Meal", back_populates="waste_log")
    items: Mapped[list["WasteLogItem"]] = relationship(
        "WasteLogItem",
        back_populates="waste_log",
        cascade="all, delete-orphan",
        lazy="selectin",
    )


class WasteLogItem(Base):
    __tablename__ = "waste_log_items"
    __table_args__ = (
        UniqueConstraint("waste_log_id", "meal_item_id", name="uq_waste_log_items_pair"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    waste_log_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("waste_logs.id", ondelete="CASCADE"), nullable=False, index=True
    )
    meal_item_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("meal_items.id", ondelete="CASCADE"), nullable=False
    )
    food_item_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("food_items.id", ondelete="RESTRICT"), nullable=False
    )
    prepared_portions: Mapped[float] = mapped_column(Float, nullable=False)
    served_portions: Mapped[float] = mapped_column(Float, nullable=False)
    wasted_portions: Mapped[float] = mapped_column(Float, nullable=False)
    prepared_kg: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    consumed_kg: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    wasted_kg: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)

    waste_log: Mapped[WasteLog] = relationship("WasteLog", back_populates="items")
    food_item: Mapped[FoodItem] = relationship("FoodItem", lazy="selectin")


class PredictionSnapshot(Base):
    __tablename__ = "prediction_snapshots"
    __table_args__ = (
        Index("ix_pred_snap_meal_food", "meal_id", "food_item_id"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    meal_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("meals.id", ondelete="CASCADE"), nullable=False, index=True
    )
    food_item_id: Mapped[int | None] = mapped_column(
        Integer, ForeignKey("food_items.id", ondelete="CASCADE"), nullable=True
    )
    model_version: Mapped[str] = mapped_column(String(64), nullable=False)
    prediction_mode: Mapped[str] = mapped_column(String(24), nullable=False)
    confirmed_want_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    expected_attendance: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    expected_demand: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    p85_upper_demand: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    safety_margin_portions: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    recommended_portions: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    recommended_grams: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    confidence_score: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    factors_json: Mapped[list | None] = mapped_column(JSON, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=now_utc, nullable=False
    )


class MLModelRun(Base):
    __tablename__ = "ml_model_runs"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    model_version: Mapped[str] = mapped_column(String(64), unique=True, nullable=False)
    model_type: Mapped[str] = mapped_column(String(80), nullable=False)
    dataset_source: Mapped[str] = mapped_column(String(48), nullable=False)
    training_rows: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    attendance_mae: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    attendance_rmse: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    attendance_mape: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    attendance_r2: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    dish_mae: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    dish_rmse: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    dish_mape: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    dish_r2: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    baseline_attendance_mae: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    baseline_dish_mae: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    feature_importances_json: Mapped[dict | None] = mapped_column(JSON, nullable=True)
    metrics_json: Mapped[dict | None] = mapped_column(JSON, nullable=True)
    is_champion: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    trained_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=now_utc, nullable=False
    )
