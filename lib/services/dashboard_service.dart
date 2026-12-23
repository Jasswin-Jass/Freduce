import '../core/network/api_client.dart';
import '../models/course_year_demand.dart';
import '../models/food_prediction.dart';
import '../models/meal_food_demand.dart';
import '../models/ml_models.dart';

class DashboardService {
  final ApiClient _api;

  DashboardService(this._api);

  Future<List<MealFoodDemand>> getMealFoodDemand(int mealId) async {
    final data = await _api.get('/dashboard/meals/$mealId/demand') as List<dynamic>;
    return data
        .map((item) => MealFoodDemand.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<List<CourseYearDemand>> getDemandByCourseYear({
    required int mealId,
    int? courseId,
    int? studyYearId,
  }) async {
    final data = await _api.get(
      '/dashboard/meals/$mealId/demand-by-course-year',
      query: {
        'course_id': courseId,
        'study_year_id': studyYearId,
      },
    ) as List<dynamic>;
    return data
        .map((item) => CourseYearDemand.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<List<FoodPrediction>> getFoodPredictions(
    int mealId, {
    double safetyBlend = 0.35,
  }) async {
    final data = await _api.get(
      '/dashboard/meals/$mealId/predictions',
      query: {'safety_blend': safetyBlend},
    ) as List<dynamic>;
    return data
        .map((item) => FoodPrediction.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<MealForecast> getFullMealForecast(
    int mealId, {
    double safetyBlend = 0.35,
  }) async {
    final data = await _api.get(
      '/predictions/meals/$mealId',
      query: {'safety_blend': safetyBlend},
    ) as Map<String, dynamic>;
    return MealForecast.fromJson(data);
  }

  Future<MLMetrics> getMlMetrics() async {
    final data = await _api.get('/ml/metrics') as Map<String, dynamic>;
    return MLMetrics.fromJson(data);
  }

  Future<MLMetrics> retrainMlModel() async {
    final data = await _api.post('/ml/retrain') as Map<String, dynamic>;
    return MLMetrics.fromJson(data);
  }

  Future<SimulateForecastResult> simulateForecast({
    required String mealDate,
    required String mealType,
    required int totalEnrolledStudents,
    required int declaredYesStudents,
    required int declaredResponseCount,
    required bool isHoliday,
    required bool isPreHoliday,
    required bool isExamPeriod,
    required bool isSpecialMenu,
    required double safetyBlend,
  }) async {
    final data = await _api.post(
      '/predictions/simulate',
      body: {
        'meal_date': mealDate,
        'meal_type': mealType,
        'total_enrolled_students': totalEnrolledStudents,
        'declared_yes_students': declaredYesStudents,
        'declared_response_count': declaredResponseCount,
        'is_holiday': isHoliday,
        'is_pre_holiday': isPreHoliday,
        'is_exam_period': isExamPeriod,
        'is_special_menu': isSpecialMenu,
        'safety_blend': safetyBlend,
      },
    ) as Map<String, dynamic>;
    return SimulateForecastResult.fromJson(data);
  }
}
