import '../core/network/api_client.dart';
import '../models/actionable_meal_group.dart';
import '../models/meal.dart';
import '../models/meal_item.dart';

class MealService {
  final ApiClient _api;

  MealService(this._api);

  Future<List<Meal>> getTodayMeals([String? dateStr]) async {
    final data = await _api.get(
      '/meals/today',
      query: dateStr != null ? {'meal_date': dateStr} : null,
    ) as List<dynamic>;
    return data
        .map((json) => Meal.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  Future<List<Meal>> getUpcomingMeals({int limitDays = 7}) async {
    final data = await _api.get(
      '/meals/upcoming',
      query: {'days': limitDays},
    ) as List<dynamic>;
    return data
        .map((json) => Meal.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  Future<List<ActionableMealGroup>> getActionableMealGroups({int limitDays = 7}) async {
    final meals = await getUpcomingMeals(limitDays: limitDays);
    return groupMealsByDate(meals);
  }

  static List<ActionableMealGroup> groupMealsByDate(List<Meal> meals) {
    if (meals.isEmpty) return [];

    final Map<String, List<Meal>> grouped = {};
    for (final meal in meals) {
      grouped.putIfAbsent(meal.mealDate, () => []).add(meal);
    }

    final sortedDates = grouped.keys.toList()..sort();
    final List<ActionableMealGroup> groups = [];
    bool foundNextActionable = false;

    for (final dateStr in sortedDates) {
      final dateMeals = grouped[dateStr]!;
      final date = DateTime.tryParse(dateStr) ?? DateTime.now();
      final isActionable = dateMeals.any((m) => m.isActionable);

      DateTime? earliestDeadline;
      for (final m in dateMeals) {
        if (m.responseDeadline != null && m.isActionable) {
          if (earliestDeadline == null ||
              m.responseDeadline!.isBefore(earliestDeadline)) {
            earliestDeadline = m.responseDeadline;
          }
        }
      }

      final isNext = isActionable && !foundNextActionable;
      if (isNext) {
        foundNextActionable = true;
      }

      groups.add(
        ActionableMealGroup(
          mealDate: dateStr,
          date: date,
          meals: dateMeals,
          isActionable: isActionable,
          earliestDeadline: earliestDeadline,
          isNextActionable: isNext,
        ),
      );
    }

    return groups;
  }

  Future<Meal?> getMealWithFoodItems(int mealId) async {
    try {
      final data = await _api.get('/meals/$mealId');
      if (data == null) return null;
      return Meal.fromJson(data as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<List<MealItem>> getMealItems(int mealId) async {
    final meal = await getMealWithFoodItems(mealId);
    return meal?.mealItems ?? [];
  }
}
