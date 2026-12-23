from datetime import date, datetime
from pydantic import BaseModel, Field


class FoodPredictionOut(BaseModel):
    food_item_id: int
    food_name: str
    category: str = "curry"
    portion_grams: float
    confirmed_want_count: int
    historical_no_show_rate: float
    expected_demand: float
    p85_upper_demand: float = 0.0
    safety_margin_portions: int = 0
    recommended_portions: int
    recommended_grams: float
    prediction_mode: str = "ml"  # ml | heuristic
    model_version: str = "heuristic-v1"
    confidence_score: float = 0.0
    historical_take_rate: float = 0.0
    historical_waste_rate: float = 0.0
    explanation_factors: list[str] = []


class MealForecastOut(BaseModel):
    meal_id: int
    meal_date: str
    meal_type: str
    menu_name: str
    total_enrolled_students: int
    declared_yes_students: int
    declared_response_count: int
    expected_attendance: int
    expected_attendance_p85: int
    safety_blend: float
    calendar_context: str
    prediction_mode: str
    model_version: str
    confidence_score: float
    explanation_factors: list[str] = []
    dishes: list[FoodPredictionOut] = []


class SimulateForecastRequest(BaseModel):
    meal_date: date
    meal_type: str = Field(pattern="^(breakfast|lunch|dinner)$")
    total_enrolled_students: int = Field(default=800, gt=0, le=5000)
    declared_yes_students: int = Field(default=620, ge=0, le=5000)
    declared_response_count: int = Field(default=700, ge=0, le=5000)
    is_holiday: bool = False
    is_pre_holiday: bool = False
    is_exam_period: bool = False
    is_special_menu: bool = False
    safety_blend: float = Field(default=0.35, ge=0.0, le=1.0)
    dish_ids: list[int] = []


class SimulateDishResult(BaseModel):
    food_item_id: int
    food_name: str
    category: str
    portion_grams: int
    expected_portions: float
    recommended_portions: int
    recommended_kg: float
    take_rate_pct: float


class SimulateForecastResponse(BaseModel):
    meal_date: str
    meal_type: str
    expected_attendance: int
    expected_attendance_p85: int
    safety_blend: float
    model_version: str
    explanation_factors: list[str]
    dishes: list[SimulateDishResult]


class ModelBenchmarkRow(BaseModel):
    model_name: str
    attendance_mae: float
    attendance_rmse: float
    attendance_mape: float
    attendance_r2: float
    dish_mae: float
    dish_rmse: float
    dish_mape: float
    dish_r2: float


class MLMetricsResponse(BaseModel):
    champion_version: str
    model_type: str
    dataset_source: str
    training_rows_meals: int
    training_rows_dishes: int
    holdout_rows_meals: int
    holdout_rows_dishes: int
    attendance_mae: float
    attendance_rmse: float
    attendance_mape: float
    attendance_r2: float
    dish_mae: float
    dish_rmse: float
    dish_mape: float
    dish_r2: float
    baseline_attendance_mae: float
    baseline_dish_mae: float
    attendance_mae_improvement_pct: float
    dish_mae_improvement_pct: float
    trained_at: datetime | None = None
    benchmarks: list[ModelBenchmarkRow] = []
    attendance_feature_importances: dict[str, float] = {}
    dish_feature_importances: dict[str, float] = {}
    live_evaluation: dict = {}
