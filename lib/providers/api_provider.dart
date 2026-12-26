import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/network/api_client.dart';
import '../core/network/token_storage.dart';
import '../services/attendance_service.dart';
import '../services/auth_service.dart';
import '../services/dashboard_service.dart';
import '../services/meal_service.dart';
import '../services/menu_service.dart';
import '../services/profile_service.dart';
import '../services/response_service.dart';
import '../services/student_admin_service.dart';
import '../services/waste_service.dart';
import 'auth_provider.dart';

final tokenStorageProvider = Provider<TokenStorage>((ref) {
  return TokenStorage();
});

final apiClientProvider = Provider<ApiClient>((ref) {
  final storage = ref.watch(tokenStorageProvider);
  return ApiClient(
    tokenStorage: storage,
    onUnauthorized: () {
      ref.read(authNotifierProvider.notifier).forceSignOut();
    },
  );
});

final authServiceProvider = Provider<AuthService>((ref) {
  final api = ref.watch(apiClientProvider);
  final storage = ref.watch(tokenStorageProvider);
  return AuthService(api, storage);
});

final profileServiceProvider = Provider<ProfileService>((ref) {
  return ProfileService(ref.watch(apiClientProvider));
});

final mealServiceProvider = Provider<MealService>((ref) {
  return MealService(ref.watch(apiClientProvider));
});

final menuServiceProvider = Provider<MenuService>((ref) {
  return MenuService(ref.watch(apiClientProvider));
});

final responseServiceProvider = Provider<ResponseService>((ref) {
  return ResponseService(ref.watch(apiClientProvider));
});

final wasteServiceProvider = Provider<WasteService>((ref) {
  return WasteService(ref.watch(apiClientProvider));
});

final dashboardServiceProvider = Provider<DashboardService>((ref) {
  return DashboardService(ref.watch(apiClientProvider));
});

final attendanceServiceProvider = Provider<AttendanceService>((ref) {
  return AttendanceService(ref.watch(apiClientProvider));
});

final studentAdminServiceProvider = Provider<StudentAdminService>((ref) {
  return StudentAdminService(ref.watch(apiClientProvider));
});
