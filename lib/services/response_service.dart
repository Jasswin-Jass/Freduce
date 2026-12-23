import '../core/network/api_client.dart';
import '../models/food_response.dart';

class ResponseService {
  final ApiClient _api;

  ResponseService(this._api);

  Future<List<FoodResponse>> getCurrentUserResponses({
    required int mealId,
  }) async {
    final data = await _api.get('/meals/$mealId/my-responses') as List<dynamic>;
    return data
        .map((json) => FoodResponse.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  Future<void> saveResponses({
    required int mealId,
    required Map<int, bool> mealItemResponses,
  }) async {
    if (mealItemResponses.isEmpty) return;
    final serialized = mealItemResponses.map(
      (k, v) => MapEntry(k.toString(), v),
    );
    await _api.put(
      '/responses',
      body: {
        'meal_id': mealId,
        'responses': serialized,
      },
    );
  }
}
