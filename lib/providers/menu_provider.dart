import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/food_item.dart';
import '../models/meal.dart';
import '../models/meal_edit_data.dart';
import 'api_provider.dart';
import 'meal_provider.dart';

final adminUpcomingMealsProvider =
    FutureProvider.family<List<Meal>, int?>((ref, days) async {
  return ref.watch(menuServiceProvider).getUpcomingMealsForAdmin(days: days);
});

final adminFoodItemsProvider = FutureProvider<List<FoodItem>>((ref) async {
  return ref.watch(menuServiceProvider).getActiveFoodItems();
});

final mealEditDataProvider =
    FutureProvider.family<MealEditData?, int>((ref, mealId) async {
  return ref.watch(menuServiceProvider).getMealForEditing(mealId);
});

class MealCreationNotifier extends Notifier<AsyncValue<Meal?>> {
  @override
  AsyncValue<Meal?> build() => const AsyncValue.data(null);

  Future<Meal> createMeal({
    required String mealDate,
    required String mealType,
    required String menuName,
    required DateTime responseDeadline,
    required List<MealItemEditData> items,
    bool isSpecialMenu = false,
  }) async {
    state = const AsyncValue.loading();
    try {
      final created = await ref.read(menuServiceProvider).createMealWithItems(
            mealDate: mealDate,
            mealType: mealType,
            menuName: menuName,
            responseDeadline: responseDeadline,
            items: items,
            isSpecialMenu: isSpecialMenu,
          );
      ref.invalidate(adminUpcomingMealsProvider);
      ref.invalidate(todayMealsProvider);
      ref.invalidate(upcomingMealsProvider);
      ref.invalidate(actionableMealGroupsProvider);
      state = AsyncValue.data(created);
      return created;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }
}

final mealCreationNotifierProvider =
    NotifierProvider<MealCreationNotifier, AsyncValue<Meal?>>(
        MealCreationNotifier.new);

class MealEditNotifier extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  Future<void> updateMeal({
    required int mealId,
    required String menuName,
    required DateTime responseDeadline,
    required List<MealItemEditData> currentItems,
    required List<int> itemIdsToDelete,
    bool? isSpecialMenu,
  }) async {
    state = const AsyncValue.loading();
    try {
      await ref.read(menuServiceProvider).updateMealWithItems(
            mealId: mealId,
            menuName: menuName,
            responseDeadline: responseDeadline,
            currentItems: currentItems,
            itemIdsToDelete: itemIdsToDelete,
            isSpecialMenu: isSpecialMenu,
          );
      ref.invalidate(adminUpcomingMealsProvider);
      ref.invalidate(mealEditDataProvider(mealId));
      ref.invalidate(mealDetailProvider(mealId));
      ref.invalidate(todayMealsProvider);
      ref.invalidate(upcomingMealsProvider);
      ref.invalidate(actionableMealGroupsProvider);
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }
}

final mealEditNotifierProvider =
    NotifierProvider<MealEditNotifier, AsyncValue<void>>(
        MealEditNotifier.new);
