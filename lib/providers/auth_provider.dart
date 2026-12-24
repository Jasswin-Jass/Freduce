import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/profile.dart';
import 'api_provider.dart';

class AuthSessionState {
  final bool initialized;
  final Profile? user;

  const AuthSessionState({
    required this.initialized,
    this.user,
  });

  bool get isLoggedIn => user != null;
  bool get isStaffAdmin => user?.isStaffAdmin ?? false;
  bool get isStudent => user?.isStudent ?? false;
}

class AuthNotifier extends Notifier<AsyncValue<AuthSessionState>> {
  @override
  AsyncValue<AuthSessionState> build() {
    Future.microtask(_restoreSession);
    return const AsyncValue.data(AuthSessionState(initialized: false));
  }

  Future<void> _restoreSession() async {
    try {
      final authService = ref.read(authServiceProvider);
      final profile = await authService.restoreSession();
      state = AsyncValue.data(AuthSessionState(initialized: true, user: profile));
    } catch (_) {
      state = const AsyncValue.data(AuthSessionState(initialized: true));
    }
  }

  Future<Profile> signIn({
    required String email,
    required String password,
    String? expectedRole,
  }) async {
    state = const AsyncValue.loading();
    try {
      final profile = await ref.read(authServiceProvider).signIn(
            email: email,
            password: password,
            expectedRole: expectedRole,
          );
      state = AsyncValue.data(AuthSessionState(initialized: true, user: profile));
      return profile;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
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
    state = const AsyncValue.loading();
    try {
      final profile = await ref.read(authServiceProvider).signUpStudent(
            email: email,
            password: password,
            fullName: fullName,
            rollNumber: rollNumber,
            courseId: courseId,
            studyYearId: studyYearId,
            hostelId: hostelId,
          );
      state = AsyncValue.data(AuthSessionState(initialized: true, user: profile));
      return profile;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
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
    state = const AsyncValue.loading();
    try {
      final profile = await ref.read(authServiceProvider).registerHostel(
            collegeName: collegeName,
            hostelName: hostelName,
            hostelCode: hostelCode,
            totalEnrolledStudents: totalEnrolledStudents,
            defaultSafetyMarginPct: defaultSafetyMarginPct,
            fullName: fullName,
            email: email,
            password: password,
          );
      state = AsyncValue.data(AuthSessionState(initialized: true, user: profile));
      return profile;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  Future<void> signOut() async {
    try {
      await ref.read(authServiceProvider).signOut();
    } finally {
      state = const AsyncValue.data(AuthSessionState(initialized: true));
    }
  }

  void forceSignOut() {
    ref.read(tokenStorageProvider).clear();
    state = const AsyncValue.data(AuthSessionState(initialized: true));
  }
}

final authNotifierProvider =
    NotifierProvider<AuthNotifier, AsyncValue<AuthSessionState>>(
        AuthNotifier.new);

final currentUserProvider = Provider<Profile?>((ref) {
  final auth = ref.watch(authNotifierProvider);
  return auth.asData?.value.user;
});
