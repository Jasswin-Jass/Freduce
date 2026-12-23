import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/food_response.dart';
import 'api_provider.dart';
import 'auth_provider.dart';
import 'profile_provider.dart';

final userMealResponsesProvider =
    FutureProvider.family<List<FoodResponse>, int>((ref, mealId) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return [];
  return ref.watch(responseServiceProvider).getCurrentUserResponses(mealId: mealId);
});

class SaveResponsesNotifier extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  Future<void> saveResponses({
    required int mealId,
    required Map<int, bool> mealItemResponses,
  }) async {
    final user = ref.read(currentUserProvider);
    if (user == null) throw Exception('User is not authenticated');

    state = const AsyncValue.loading();
    try {
      await ref.read(responseServiceProvider).saveResponses(
            mealId: mealId,
            mealItemResponses: mealItemResponses,
          );
      ref.invalidate(userMealResponsesProvider(mealId));
      ref.invalidate(studentMealHistoryProvider);
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }
}

final saveResponsesNotifierProvider =
    NotifierProvider<SaveResponsesNotifier, AsyncValue<void>>(
        SaveResponsesNotifier.new);
