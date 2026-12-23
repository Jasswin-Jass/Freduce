import '../core/network/api_client.dart';
import '../models/sustainability_models.dart';
import '../models/waste_log.dart';
import '../models/waste_statistic.dart';

class WasteService {
  final ApiClient _api;

  WasteService(this._api);

  Future<WasteLog?> getWasteLogForMeal(int mealId) async {
    final data = await _api.get('/waste/meals/$mealId');
    if (data == null) return null;
    return WasteLog.fromJson(data as Map<String, dynamic>);
  }

  Future<WasteLog> createWasteLog({
    required int mealId,
    required double preparedPortions,
    required double servedPortions,
    required double wastedPortions,
    int? actualAttendanceCount,
    String? notes,
    List<WasteLogItem> items = const [],
  }) async {
    final data = await _api.post(
      '/waste',
      body: {
        'meal_id': mealId,
        'prepared_portions': preparedPortions,
        'served_portions': servedPortions,
        'wasted_portions': wastedPortions,
        'actual_attendance_count': actualAttendanceCount,
        'notes': notes?.trim().isNotEmpty == true ? notes!.trim() : null,
        'items': items.map((e) => e.toInputJson()).toList(),
      },
    ) as Map<String, dynamic>;
    return WasteLog.fromJson(data);
  }

  Future<WasteLog> updateWasteLog({
    required int wasteLogId,
    required double preparedPortions,
    required double servedPortions,
    required double wastedPortions,
    int? actualAttendanceCount,
    String? notes,
    List<WasteLogItem> items = const [],
  }) async {
    final data = await _api.put(
      '/waste/$wasteLogId',
      body: {
        'prepared_portions': preparedPortions,
        'served_portions': servedPortions,
        'wasted_portions': wastedPortions,
        'actual_attendance_count': actualAttendanceCount,
        'notes': notes?.trim().isNotEmpty == true ? notes!.trim() : null,
        'items': items.map((e) => e.toInputJson()).toList(),
      },
    ) as Map<String, dynamic>;
    return WasteLog.fromJson(data);
  }

  Future<List<WasteStatistic>> getWasteStatistics({int days = 7}) async {
    final data = await _api.get(
      '/waste/statistics',
      query: {'days': days},
    ) as List<dynamic>;
    return data
        .map((item) => WasteStatistic.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<SustainabilityImpact> getSustainabilityImpact({int days = 30}) async {
    final data = await _api.get(
      '/waste/sustainability-impact',
      query: {'days': days},
    ) as Map<String, dynamic>;
    return SustainabilityImpact.fromJson(data);
  }

  Future<List<WasteLog>> getWasteLogs({int limit = 20}) async {
    final data = await _api.get(
      '/waste/logs',
      query: {'limit': limit},
    ) as List<dynamic>;
    return data
        .map((json) => WasteLog.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  Future<List<WasteLog>> getWeeklyWasteLogs() => getWasteLogs(limit: 21);
}
