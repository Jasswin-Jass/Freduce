import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/admin_student.dart';
import 'api_provider.dart';

final hostelStudentsProvider =
    FutureProvider.family<List<AdminStudent>, String>((ref, search) async {
  return ref.read(studentAdminServiceProvider).listStudents(search: search);
});
