import '../core/network/api_client.dart';
import '../models/attendance_models.dart';

class AttendanceService {
  final ApiClient _api;

  AttendanceService(this._api);

  Future<BarcodeScanResponse> scanBarcode({
    required int mealId,
    required String barcodeValue,
    String scanSource = 'hid_scanner',
  }) async {
    final data = await _api.post(
      '/attendance/scan',
      body: {
        'meal_id': mealId,
        'barcode_value': barcodeValue.trim().toUpperCase(),
        'scan_source': scanSource,
      },
    ) as Map<String, dynamic>;
    return BarcodeScanResponse.fromJson(data);
  }

  Future<MealAttendanceSummary> getMealAttendanceSummary(int mealId) async {
    final data = await _api.get('/attendance/meals/$mealId') as Map<String, dynamic>;
    return MealAttendanceSummary.fromJson(data);
  }
}
