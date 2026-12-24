import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/course.dart';
import '../models/hostel.dart';
import '../models/profile.dart';
import '../models/student_history.dart';
import '../models/study_year.dart';
import 'api_provider.dart';
import 'auth_provider.dart';

final currentProfileProvider = FutureProvider<Profile?>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;
  // Already have full relational profile from login/restore; refresh in background
  try {
    return await ref.watch(profileServiceProvider).getCurrentProfile() ?? user;
  } catch (_) {
    return user;
  }
});

final hostelsListProvider = FutureProvider<List<Hostel>>((ref) async {
  return ref.watch(profileServiceProvider).getHostels();
});

final coursesListProvider = FutureProvider<List<Course>>((ref) async {
  return ref.watch(profileServiceProvider).getCourses();
});

final studyYearsListProvider = FutureProvider<List<StudyYear>>((ref) async {
  return ref.watch(profileServiceProvider).getStudyYears();
});

final studentMealHistoryProvider =
    FutureProvider<StudentMealHistory>((ref) async {
  return ref.watch(authServiceProvider).getMyMealHistory();
});
