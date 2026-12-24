from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import require_admin, require_hostel_id
from app.database import get_db
from app.ml.predictor import predictor
from app.ml.train import train_and_benchmark
from app.models.entities import FoodItem, MLModelRun, Meal, PredictionSnapshot, User, WasteLog, WasteLogItem
from app.schemas.prediction import (
    FoodPredictionOut,
    MLMetricsResponse,
    MealForecastOut,
    ModelBenchmarkRow,
    SimulateDishResult,
    SimulateForecastRequest,
    SimulateForecastResponse,
)
from app.services.forecasting_service import compute_meal_forecast

router = APIRouter(tags=["ML Demand Forecasting"])


@router.get("/dashboard/meals/{meal_id}/predictions", response_model=list[FoodPredictionOut])
async def get_meal_food_predictions(
    meal_id: int,
    safety_blend: float = Query(default=0.35, ge=0.0, le=1.0),
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    """Legacy-compatible flat list of per-dish predictions for MealDetailScreen."""
    hostel_id = require_hostel_id(admin)
    meal = await db.get(Meal, meal_id)
    if meal is None or meal.hostel_id != hostel_id:
        raise HTTPException(status_code=404, detail="Meal not found.")
    forecast = await compute_meal_forecast(
        db, meal, safety_blend=safety_blend, persist_snapshot=True
    )
    return forecast.dishes


@router.get("/predictions/meals/{meal_id}", response_model=MealForecastOut)
async def get_full_meal_forecast(
    meal_id: int,
    safety_blend: float = Query(default=0.35, ge=0.0, le=1.0),
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    """Rich two-stage ML forecast: meal attendance + quantile p85 + dish portions + factors."""
    hostel_id = require_hostel_id(admin)
    meal = await db.get(Meal, meal_id)
    if meal is None or meal.hostel_id != hostel_id:
        raise HTTPException(status_code=404, detail="Meal not found.")
    return await compute_meal_forecast(
        db, meal, safety_blend=safety_blend, persist_snapshot=True
    )


@router.post("/predictions/simulate", response_model=SimulateForecastResponse)
async def simulate_forecast(
    payload: SimulateForecastRequest,
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    """What-if simulator: test holidays, exams, special menus, and safety margin policy."""
    dow = payload.meal_date.weekday()
    is_weekend = dow >= 5
    is_monsoon = payload.meal_date.month in (10, 11, 12)

    exp_att, att_p85, mode, factors = predictor.predict_attendance(
        meal_type=payload.meal_type,
        dow=dow,
        month=payload.meal_date.month,
        is_weekend=is_weekend,
        is_holiday=payload.is_holiday,
        is_pre_holiday=payload.is_pre_holiday,
        is_post_holiday=False,
        is_exam_period=payload.is_exam_period,
        is_special_day=False,
        is_special_menu=payload.is_special_menu,
        is_monsoon_season=is_monsoon,
        total_enrolled_students=payload.total_enrolled_students,
        declared_response_count=payload.declared_response_count,
        declared_yes_students=payload.declared_yes_students,
    )

    if payload.dish_ids:
        res = await db.execute(select(FoodItem).where(FoodItem.id.in_(payload.dish_ids)))
        dishes = list(res.scalars().all())
    else:
        default_names = {
            "breakfast": ["Idli", "Sambar", "Coconut Chutney", "Medu Vadai"],
            "lunch": ["Rice", "Sambar", "Vegetable Curry", "Curd"],
            "dinner": ["Chapathi", "Veg Kurma", "Curd Rice"],
        }[payload.meal_type]
        res = await db.execute(select(FoodItem).where(FoodItem.name.in_(default_names)))
        dishes = list(res.scalars().all())

    sim_dishes: list[SimulateDishResult] = []
    for fi in dishes:
        # Approximate dish opt-in count using prior take rate relative to declared yes
        prior_take = predictor.get_priors().get("dish_take_rate", {}).get(fi.name, 0.80)
        approx_want = int(round(payload.declared_yes_students * min(0.98, prior_take + 0.02)))
        dp = predictor.predict_dish(
            dish_name=fi.name,
            category=fi.category,
            portion_grams=fi.default_portion_grams,
            is_veg=fi.is_veg,
            meal_type=payload.meal_type,
            dow=dow,
            is_weekend=is_weekend,
            is_holiday=payload.is_holiday,
            is_pre_holiday=payload.is_pre_holiday,
            is_exam_period=payload.is_exam_period,
            is_special_menu=payload.is_special_menu,
            is_monsoon_season=is_monsoon,
            expected_attendance=exp_att,
            declared_yes_students=payload.declared_yes_students,
            dish_declared_want_count=approx_want,
            safety_blend=payload.safety_blend,
        )
        sim_dishes.append(
            SimulateDishResult(
                food_item_id=fi.id,
                food_name=fi.name,
                category=fi.category,
                portion_grams=fi.default_portion_grams,
                expected_portions=dp["expected_demand"],
                recommended_portions=dp["recommended_portions"],
                recommended_kg=round(dp["recommended_grams"] / 1000.0, 1),
                take_rate_pct=round(dp["historical_take_rate"] * 100.0, 1),
            )
        )

    return SimulateForecastResponse(
        meal_date=payload.meal_date.isoformat(),
        meal_type=payload.meal_type,
        expected_attendance=int(round(exp_att)),
        expected_attendance_p85=int(round(att_p85)),
        safety_blend=payload.safety_blend,
        model_version=predictor.metadata.get("champion_version", "heuristic-v1") if mode == "ml" else "heuristic-v1",
        explanation_factors=factors,
        dishes=sim_dishes,
    )


@router.get("/ml/metrics", response_model=MLMetricsResponse)
async def get_ml_metrics(
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    if not predictor.is_loaded:
        predictor.load(auto_train_if_missing=False)
    meta = predictor.metadata
    if not meta:
        raise HTTPException(
            status_code=503,
            detail="ML model has not been trained yet. Call POST /api/ml/retrain first.",
        )

    # Also compute live DB prediction error stats scoped strictly to this hostel
    hostel_id = require_hostel_id(admin)
    att_res = await db.execute(
        select(PredictionSnapshot.expected_attendance, WasteLog.actual_attendance_count)
        .join(WasteLog, WasteLog.meal_id == PredictionSnapshot.meal_id)
        .join(Meal, Meal.id == WasteLog.meal_id)
        .where(
            Meal.hostel_id == hostel_id,
            PredictionSnapshot.food_item_id.is_(None),
            WasteLog.actual_attendance_count.is_not(None),
        )
    )
    att_pairs = [(p, a) for p, a in att_res.all() if a is not None]
    live_att_mae = (
        round(sum(abs(p - a) for p, a in att_pairs) / len(att_pairs), 2)
        if att_pairs
        else None
    )

    dish_res = await db.execute(
        select(PredictionSnapshot.expected_demand, WasteLogItem.served_portions)
        .join(WasteLog, WasteLog.meal_id == PredictionSnapshot.meal_id)
        .join(Meal, Meal.id == WasteLog.meal_id)
        .join(
            WasteLogItem,
            (WasteLogItem.waste_log_id == WasteLog.id)
            & (WasteLogItem.food_item_id == PredictionSnapshot.food_item_id),
        )
        .where(Meal.hostel_id == hostel_id, PredictionSnapshot.food_item_id.is_not(None))
    )
    dish_pairs = list(dish_res.all())
    live_dish_mae = (
        round(sum(abs(p - a) for p, a in dish_pairs) / len(dish_pairs), 2)
        if dish_pairs
        else None
    )

    return MLMetricsResponse(
        champion_version=meta["champion_version"],
        model_type=meta["model_type"],
        dataset_source=meta["dataset_source"],
        training_rows_meals=meta["training_rows_meals"],
        training_rows_dishes=meta["training_rows_dishes"],
        holdout_rows_meals=meta["holdout_rows_meals"],
        holdout_rows_dishes=meta["holdout_rows_dishes"],
        attendance_mae=meta["attendance_mae"],
        attendance_rmse=meta["attendance_rmse"],
        attendance_mape=meta["attendance_mape"],
        attendance_r2=meta["attendance_r2"],
        dish_mae=meta["dish_mae"],
        dish_rmse=meta["dish_rmse"],
        dish_mape=meta["dish_mape"],
        dish_r2=meta["dish_r2"],
        baseline_attendance_mae=meta["baseline_attendance_mae"],
        baseline_dish_mae=meta["baseline_dish_mae"],
        attendance_mae_improvement_pct=meta["attendance_mae_improvement_pct"],
        dish_mae_improvement_pct=meta["dish_mae_improvement_pct"],
        trained_at=meta.get("trained_at"),
        benchmarks=[ModelBenchmarkRow(**b) for b in meta.get("benchmarks", [])],
        attendance_feature_importances=meta.get("attendance_feature_importances", {}),
        dish_feature_importances=meta.get("dish_feature_importances", {}),
        live_evaluation={
            "evaluated_meals": len(att_pairs),
            "evaluated_dish_records": len(dish_pairs),
            "live_attendance_mae": live_att_mae,
            "live_dish_mae": live_dish_mae,
        },
    )


@router.post("/ml/retrain", response_model=MLMetricsResponse)
async def retrain_ml_model(
    admin: User = Depends(require_admin),
    db: AsyncSession = Depends(get_db),
):
    """Retrain & benchmark all candidates on Tamil Nadu dataset (and record run in DB)."""
    meta = train_and_benchmark(dataset_source="synthetic_tamil_nadu")
    predictor.load(auto_train_if_missing=False)

    # Mark previous runs non-champion and record new champion
    await db.execute(MLModelRun.__table__.update().values(is_champion=False))
    db.add(
        MLModelRun(
            model_version=meta["champion_version"],
            model_type=meta["model_type"],
            dataset_source=meta["dataset_source"],
            training_rows=meta["training_rows_meals"],
            attendance_mae=meta["attendance_mae"],
            attendance_rmse=meta["attendance_rmse"],
            attendance_mape=meta["attendance_mape"],
            attendance_r2=meta["attendance_r2"],
            dish_mae=meta["dish_mae"],
            dish_rmse=meta["dish_rmse"],
            dish_mape=meta["dish_mape"],
            dish_r2=meta["dish_r2"],
            baseline_attendance_mae=meta["baseline_attendance_mae"],
            baseline_dish_mae=meta["baseline_dish_mae"],
            feature_importances_json={
                "attendance": meta.get("attendance_feature_importances", {}),
                "dish": meta.get("dish_feature_importances", {}),
            },
            metrics_json=meta,
            is_champion=True,
        )
    )
    await db.commit()
    return await get_ml_metrics(admin=admin, db=db)
