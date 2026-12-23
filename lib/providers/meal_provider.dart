import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/actionable_meal_group.dart';
import '../models/meal.dart';
import 'api_provider.dart';

final todayMealsProvider = FutureProvider<List<Meal>>((ref) async {
  return ref.watch(mealServiceProvider).getTodayMeals();
});

final upcomingMealsProvider = FutureProvider<List<Meal>>((ref) async {
  return ref.watch(mealServiceProvider).getUpcomingMeals(limitDays: 14);
});

final actionableMealGroupsProvider =
    FutureProvider<List<ActionableMealGroup>>((ref) async {
  return ref.watch(mealServiceProvider).getActionableMealGroups(limitDays: 14);
});

final nextActionableMealGroupProvider =
    Provider<AsyncValue<ActionableMealGroup?>>((ref) {
  final groupsAsync = ref.watch(actionableMealGroupsProvider);
  return groupsAsync.whenData((groups) {
    if (groups.isEmpty) return null;
    try {
      return groups.firstWhere((g) => g.isNextActionable);
    } catch (_) {
      return groups.first;
    }
  });
});

final mealDetailProvider =
    FutureProvider.family<Meal?, int>((ref, mealId) async {
  return ref.watch(mealServiceProvider).getMealWithFoodItems(mealId);
});
