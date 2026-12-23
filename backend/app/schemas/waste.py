from datetime import datetime
from pydantic import BaseModel, Field
from app.schemas.meal import MealOut


class WasteLogItemInput(BaseModel):
    meal_item_id: int
    prepared_portions: float = Field(ge=0)
    served_portions: float = Field(ge=0)
    wasted_portions: float = Field(ge=0)


class WasteLogItemOut(BaseModel):
    id: int
    meal_item_id: int
    food_item_id: int
    food_name: str
    portion_grams: int
    prepared_portions: float
    served_portions: float
    wasted_portions: float
    prepared_kg: float
    consumed_kg: float
    wasted_kg: float
    waste_percentage: float


class WasteLogCreateRequest(BaseModel):
    meal_id: int
    prepared_portions: float = Field(ge=0)
    served_portions: float = Field(ge=0)
    wasted_portions: float = Field(ge=0)
    actual_attendance_count: int | None = Field(default=None, ge=0)
    notes: str | None = None
    items: list[WasteLogItemInput] = []


class WasteLogUpdateRequest(BaseModel):
    prepared_portions: float = Field(ge=0)
    served_portions: float = Field(ge=0)
    wasted_portions: float = Field(ge=0)
    actual_attendance_count: int | None = Field(default=None, ge=0)
    notes: str | None = None
    items: list[WasteLogItemInput] = []


class WasteLogOut(BaseModel):
    id: int
    meal_id: int
    prepared_portions: float
    served_portions: float
    wasted_portions: float
    prepared_kg: float
    consumed_kg: float
    wasted_kg: float
    waste_percentage: float
    actual_attendance_count: int | None = None
    notes: str | None = None
    logged_by: str | None = None
    created_at: datetime | None = None
    items: list[WasteLogItemOut] = []
    meals: MealOut | None = None


class WasteStatisticOut(BaseModel):
    meal_date: str
    meals_logged: int
    prepared_portions: float
    served_portions: float
    wasted_portions: float
    prepared_kg: float = 0.0
    consumed_kg: float = 0.0
    wasted_kg: float = 0.0
    waste_percentage: float


class DishWasteStatOut(BaseModel):
    food_item_id: int
    food_name: str
    category: str
    meals_served: int
    prepared_kg: float
    consumed_kg: float
    wasted_kg: float
    waste_percentage: float


class SustainabilityImpactOut(BaseModel):
    days: int
    total_meals_logged: int
    total_prepared_kg: float
    total_consumed_kg: float
    total_wasted_kg: float
    overall_waste_pct: float
    estimated_cost_wasted_inr: float
    estimated_water_wasted_liters: float
    estimated_co2_wasted_kg: float
    avg_attendance_mae: float | None = None
    avg_dish_mae: float | None = None
    dish_breakdown: list[DishWasteStatOut] = []
