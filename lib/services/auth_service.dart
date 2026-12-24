import '../core/network/api_client.dart';
import '../core/network/token_storage.dart';
import '../models/profile.dart';
import '../models/student_history.dart';

class AuthService {
  final ApiClient _api;
  final TokenStorage _storage;

  AuthService(this._api, this._storage);

  Future<Profile?> restoreSession() async {
    final session = await _storage.loadSession();
    if (session == null) return null;
    try {
      final me = await _api.get('/auth/me');
      final profile = Profile.fromJson(me as Map<String, dynamic>);
      await _storage.saveSession(
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
        userJson: profile.toJson(),
      );
      return profile;
    } catch (_) {
      // Token invalid or server unreachable; fall back cleanly
      if (_storage.accessToken == null) return null;
      return Profile.fromJson(session.userJson);
    }
  }

  Future<Profile> signUpStudent({
    required String email,
    required String password,
    required String fullName,
    required String rollNumber,
    required int courseId,
    required int studyYearId,
    int? hostelId,
  }) async {
    final data = await _api.post(
      '/auth/register',
      auth: false,
      body: {
        'email': email.trim(),
        'password': password,
        'full_name': fullName.trim(),
        'roll_number': rollNumber.trim().toUpperCase(),
        'course_id': courseId,
        'study_year_id': studyYearId,
        if (hostelId != null) 'hostel_id': hostelId,
      },
    ) as Map<String, dynamic>;

    final userJson = data['user'] as Map<String, dynamic>;
    await _storage.saveSession(
      accessToken: data['access_token'] as String,
      refreshToken: data['refresh_token'] as String,
      userJson: userJson,
    );
    return Profile.fromJson(userJson);
  }

  Future<Profile> registerHostel({
    required String collegeName,
    required String hostelName,
    required String hostelCode,
    required int totalEnrolledStudents,
    required double defaultSafetyMarginPct,
    required String fullName,
    required String email,
    required String password,
  }) async {
    final data = await _api.post(
      '/auth/register-hostel',
      auth: false,
      body: {
        'college_name': collegeName.trim(),
        'hostel_name': hostelName.trim(),
        'hostel_code': hostelCode.trim().toUpperCase(),
        'total_enrolled_students': totalEnrolledStudents,
        'default_safety_margin_pct': defaultSafetyMarginPct,
        'full_name': fullName.trim(),
        'email': email.trim(),
        'password': password,
      },
    ) as Map<String, dynamic>;

    final userJson = data['user'] as Map<String, dynamic>;
    await _storage.saveSession(
      accessToken: data['access_token'] as String,
      refreshToken: data['refresh_token'] as String,
      userJson: userJson,
    );
    return Profile.fromJson(userJson);
  }

  Future<Profile> signIn({
    required String email,
    required String password,
    String? expectedRole,
  }) async {
    final data = await _api.post(
      '/auth/login',
      auth: false,
      body: {
        'email': email.trim(),
        'password': password,
        if (expectedRole != null && expectedRole.isNotEmpty)
          'expected_role': expectedRole,
      },
    ) as Map<String, dynamic>;

    final userJson = data['user'] as Map<String, dynamic>;
    await _storage.saveSession(
      accessToken: data['access_token'] as String,
      refreshToken: data['refresh_token'] as String,
      userJson: userJson,
    );
    return Profile.fromJson(userJson);
  }

  Future<void> signOut() async {
    final refresh = _storage.refreshToken;
    try {
      if (_storage.accessToken != null) {
        await _api.post(
          '/auth/logout',
          body: refresh != null ? {'refresh_token': refresh} : null,
        );
      }
    } catch (_) {
      // Clear local session regardless of network failure
    } finally {
      await _storage.clear();
    }
  }

  Future<StudentMealHistory> getMyMealHistory({int limit = 40}) async {
    final data = await _api.get('/auth/me/history', query: {'limit': limit});
    return StudentMealHistory.fromJson(data as Map<String, dynamic>);
  }
}
