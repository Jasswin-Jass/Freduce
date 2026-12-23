import '../core/network/api_client.dart';
import '../models/food_item.dart';
import '../models/meal.dart';
import '../models/meal_edit_data.dart';

class MenuService {
  final ApiClient _api;

  MenuService(this._api);

  Future<List<Meal>> getUpcomingMealsForAdmin({int? days = 14}) async {
    final data = await _api.get(
      '/meals/upcoming',
      query: days != null ? {'days': days} : null,
    ) as List<dynamic>;
    return data
        .map((json) => Meal.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  Future<List<FoodItem>> getActiveFoodItems() async {
    final data = await _api.get('/food-items') as List<dynamic>;
    return data
        .map((json) => FoodItem.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  Future<bool> checkDuplicateMeal(
    String mealDate,
    String mealType, {
    int? excludeMealId,
  }) async {
    final data = await _api.get(
      '/meals/check-duplicate',
      query: {
        'meal_date': mealDate,
        'meal_type': mealType.toLowerCase(),
        if (excludeMealId != null) 'exclude_meal_id': excludeMealId,
      },
    ) as Map<String, dynamic>;
    return data['exists'] as bool? ?? false;
  }

  Future<MealEditData?> getMealForEditing(int mealId) async {
    final data = await _api.get('/meals/$mealId/edit-data') as Map<String, dynamic>;
    final meal = Meal.fromJson(data['meal'] as Map<String, dynamic>);
    final items = (data['items'] as List<dynamic>)
        .map((raw) {
          final m = raw as Map<String, dynamic>;
          return MealItemEditData(
            id: (m['id'] as num?)?.toInt(),
            foodItemId: (m['food_item_id'] as num).toInt(),
            foodName: m['food_name']?.toString() ?? 'Food Item',
            portionGrams: (m['portion_grams'] as num?)?.toInt() ?? 0,
            hasResponses: m['has_responses'] as bool? ?? false,
            responseCount: (m['response_count'] as num?)?.toInt() ?? 0,
          );
        })
        .toList();

    return MealEditData(
      meal: meal,
      items: items,
      hasWasteLog: data['has_waste_log'] as bool? ?? false,
      isPastMeal: data['is_past_meal'] as bool? ?? false,
    );
  }

  Future<Meal> createMealWithItems({
    required String mealDate,
    required String mealType,
    required String menuName,
    required DateTime responseDeadline,
    required List<MealItemEditData> items,
    bool isSpecialMenu = false,
  }) async {
    final data = await _api.post(
      '/meals',
      body: {
        'meal_date': mealDate,
        'meal_type': mealType.toLowerCase(),
        'menu_name': menuName.trim(),
        'response_deadline': responseDeadline.toUtc().toIso8601String(),
        'is_special_menu': isSpecialMenu,
        'items': items
            .map((item) => {
                  'food_item_id': item.foodItemId,
                  'portion_grams': item.portionGrams,
                })
            .toList(),
      },
    ) as Map<String, dynamic>;
    return Meal.fromJson(data);
  }

  Future<void> updateMealWithItems({
    required int mealId,
    required String menuName,
    required DateTime responseDeadline,
    required List<MealItemEditData> currentItems,
    required List<int> itemIdsToDelete,
    bool? isSpecialMenu,
  }) async {
    await _api.put(
      '/meals/$mealId',
      body: {
        'menu_name': menuName.trim(),
        'response_deadline': responseDeadline.toUtc().toIso8601String(),
        if (isSpecialMenu != null) 'is_special_menu': isSpecialMenu,
        'current_items': currentItems
            .map((item) => {
                  if (item.id != null) 'id': item.id,
                  'food_item_id': item.foodItemId,
                  'portion_grams': item.portionGrams,
                })
            .toList(),
        'item_ids_to_delete': itemIdsToDelete,
      },
    );
  }
}
