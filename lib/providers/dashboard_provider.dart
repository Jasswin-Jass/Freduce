import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/attendance_models.dart';
import '../models/course_year_demand.dart';
import '../models/food_prediction.dart';
import '../models/meal_food_demand.dart';
import '../models/ml_models.dart';
import '../models/sustainability_models.dart';
import '../models/waste_log.dart';
import '../models/waste_statistic.dart';
import 'api_provider.dart';
import 'menu_provider.dart';

final mealFoodDemandProvider =
    FutureProvider.family<List<MealFoodDemand>, int>((ref, mealId) async {
  return ref.watch(dashboardServiceProvider).getMealFoodDemand(mealId);
});

class CourseYearDemandFilter {
  final int mealId;
  final int? courseId;
  final int? studyYearId;

  const CourseYearDemandFilter({
    required this.mealId,
    this.courseId,
    this.studyYearId,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CourseYearDemandFilter &&
          runtimeType == other.runtimeType &&
          mealId == other.mealId &&
          courseId == other.courseId &&
          studyYearId == other.studyYearId;

  @override
  int get hashCode =>
      mealId.hashCode ^ (courseId?.hashCode ?? 0) ^ (studyYearId?.hashCode ?? 0);
}

final courseYearDemandProvider =
    FutureProvider.family<List<CourseYearDemand>, CourseYearDemandFilter>(
        (ref, filter) async {
  return ref.watch(dashboardServiceProvider).getDemandByCourseYear(
        mealId: filter.mealId,
        courseId: filter.courseId,
        studyYearId: filter.studyYearId,
      );
});

final foodPredictionProvider =
    FutureProvider.family<List<FoodPrediction>, int>((ref, mealId) async {
  return ref.watch(dashboardServiceProvider).getFoodPredictions(mealId);
});

final mealForecastProvider =
    FutureProvider.family<MealForecast, int>((ref, mealId) async {
  return ref.watch(dashboardServiceProvider).getFullMealForecast(mealId);
});

final mealAttendanceSummaryProvider =
    FutureProvider.family<MealAttendanceSummary, int>((ref, mealId) async {
  return ref.watch(attendanceServiceProvider).getMealAttendanceSummary(mealId);
});

final mlMetricsProvider = FutureProvider<MLMetrics>((ref) async {
  return ref.watch(dashboardServiceProvider).getMlMetrics();
});

final sustainabilityImpactProvider =
    FutureProvider.family<SustainabilityImpact, int>((ref, days) async {
  return ref.watch(wasteServiceProvider).getSustainabilityImpact(days: days);
});

final mealWasteLogProvider =
    FutureProvider.family<WasteLog?, int>((ref, mealId) async {
  return ref.watch(wasteServiceProvider).getWasteLogForMeal(mealId);
});

final wasteStatisticsProvider =
    FutureProvider.family<List<WasteStatistic>, int>((ref, days) async {
  return ref.watch(wasteServiceProvider).getWasteStatistics(days: days);
});

final wasteLogsProvider = FutureProvider<List<WasteLog>>((ref) async {
  return ref.watch(wasteServiceProvider).getWasteLogs();
});

final weeklyWasteLogsProvider = FutureProvider<List<WasteLog>>((ref) async {
  return ref.watch(wasteServiceProvider).getWeeklyWasteLogs();
});

class WasteLogNotifier extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  void _invalidateAll(int mealId) {
    ref.invalidate(mealWasteLogProvider(mealId));
    ref.invalidate(wasteStatisticsProvider);
    ref.invalidate(sustainabilityImpactProvider);
    ref.invalidate(wasteLogsProvider);
    ref.invalidate(weeklyWasteLogsProvider);
    // Bug fix: also invalidate prediction & meal edit lock state!
    ref.invalidate(foodPredictionProvider(mealId));
    ref.invalidate(mealForecastProvider(mealId));
    ref.invalidate(mealEditDataProvider(mealId));
    ref.invalidate(mlMetricsProvider);
  }

  Future<void> createWasteLog({
    required int mealId,
    required double preparedPortions,
    required double servedPortions,
    required double wastedPortions,
    int? actualAttendanceCount,
    String? notes,
    List<WasteLogItem> items = const [],
  }) async {
    state = const AsyncValue.loading();
    try {
      await ref.read(wasteServiceProvider).createWasteLog(
            mealId: mealId,
            preparedPortions: preparedPortions,
            servedPortions: servedPortions,
            wastedPortions: wastedPortions,
            actualAttendanceCount: actualAttendanceCount,
            notes: notes,
            items: items,
          );
      _invalidateAll(mealId);
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  Future<void> updateWasteLog({
    required int mealId,
    required int wasteLogId,
    required double preparedPortions,
    required double servedPortions,
    required double wastedPortions,
    int? actualAttendanceCount,
    String? notes,
    List<WasteLogItem> items = const [],
  }) async {
    state = const AsyncValue.loading();
    try {
      await ref.read(wasteServiceProvider).updateWasteLog(
            wasteLogId: wasteLogId,
            preparedPortions: preparedPortions,
            servedPortions: servedPortions,
            wastedPortions: wastedPortions,
            actualAttendanceCount: actualAttendanceCount,
            notes: notes,
            items: items,
          );
      _invalidateAll(mealId);
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }
}

final wasteLogNotifierProvider =
    NotifierProvider<WasteLogNotifier, AsyncValue<void>>(WasteLogNotifier.new);
