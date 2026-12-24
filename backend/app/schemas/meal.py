from datetime import date, datetime
from pydantic import BaseModel, ConfigDict, Field


class FoodItemOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    name: str
    category: str = "curry"
    default_portion_grams: int = 150
    avg_cost_per_kg_inr: float = 120.0
    water_liters_per_kg: float = 1800.0
    co2_kg_per_kg: float = 2.5
    is_veg: bool = True
    active: bool = True
    created_at: datetime | None = None


class FoodItemCreate(BaseModel):
    name: str = Field(min_length=2, max_length=120)
    category: str = Field(default="curry", max_length=40)
    default_portion_grams: int = Field(gt=0, le=2000)
    avg_cost_per_kg_inr: float = Field(default=120.0, ge=0)
    water_liters_per_kg: float = Field(default=1800.0, ge=0)
    co2_kg_per_kg: float = Field(default=2.5, ge=0)
    is_veg: bool = True


class MealItemOut(BaseModel):
    id: int
    meal_id: int
    food_item_id: int
    portion_grams: int
    created_at: datetime | None = None
    food_items: FoodItemOut | None = None


class MealOut(BaseModel):
    id: int
    hostel_id: int | None = None
    meal_date: str
    meal_type: str
    menu_name: str
    average_portion_grams: int = 0
    response_deadline: datetime | None = None
    is_special_menu: bool = False
    created_at: datetime | None = None
    meal_items: list[MealItemOut] = []


class MealItemInput(BaseModel):
    id: int | None = None
    food_item_id: int
    portion_grams: int = Field(gt=0, le=2000)


class MealCreateRequest(BaseModel):
    meal_date: date
    meal_type: str = Field(pattern="^(breakfast|lunch|dinner)$")
    menu_name: str = Field(min_length=1, max_length=240)
    response_deadline: datetime
    is_special_menu: bool = False
    items: list[MealItemInput] = Field(min_length=1)


class MealUpdateRequest(BaseModel):
    menu_name: str = Field(min_length=1, max_length=240)
    response_deadline: datetime
    is_special_menu: bool | None = None
    current_items: list[MealItemInput] = Field(min_length=1)
    item_ids_to_delete: list[int] = []


class MealItemEditOut(BaseModel):
    id: int | None = None
    food_item_id: int
    food_name: str
    portion_grams: int
    has_responses: bool = False
    response_count: int = 0


class MealEditDataOut(BaseModel):
    meal: MealOut
    items: list[MealItemEditOut]
    has_waste_log: bool
    is_past_meal: bool


class DuplicateCheckResponse(BaseModel):
    exists: bool


class FoodResponseOut(BaseModel):
    id: int
    meal_item_id: int
    user_id: str
    wants_food: bool
    responded_at: datetime | None = None


class SaveResponsesRequest(BaseModel):
    meal_id: int
    responses: dict[int, bool]  # meal_item_id -> wants_food


class MealFoodDemandOut(BaseModel):
    food_item_id: int
    food_name: str
    portion_grams: float
    wants_count: int
    doesnt_want_count: int
    total_responses: int


class CourseYearDemandOut(BaseModel):
    food_item_id: int
    food_name: str
    course_id: int | None = None
    course_code: str | None = None
    course_name: str | None = None
    study_year_id: int | None = None
    study_year_label: str | None = None
    wants_count: int
    doesnt_want_count: int
