import 'dart:typed_data';
import '../core/network/api_client.dart';
import '../models/admin_student.dart';

class StudentAdminService {
  final ApiClient _api;

  StudentAdminService(this._api);

  Future<List<AdminStudent>> listStudents({String? search, int limit = 200}) async {
    final data = await _api.get(
      '/admin/students',
      query: {
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        'limit': limit,
      },
    ) as List<dynamic>;
    return data
        .map((e) => AdminStudent.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<AdminStudent> createStudent({
    required String fullName,
    required String email,
    required String password,
    required String rollNumber,
    required int courseId,
    required int studyYearId,
    String? barcodeValue,
  }) async {
    final trimmedBarcode = barcodeValue?.trim();
    final data = await _api.post(
      '/admin/students',
      body: {
        'full_name': fullName.trim(),
        'email': email.trim(),
        'password': password,
        'roll_number': rollNumber.trim().toUpperCase(),
        'course_id': courseId,
        'study_year_id': studyYearId,
        if (trimmedBarcode != null && trimmedBarcode.isNotEmpty)
          'barcode_value': trimmedBarcode.toUpperCase(),
      },
    ) as Map<String, dynamic>;
    return AdminStudent.fromJson(data);
  }

  Future<Uint8List> downloadTemplateBytes() async {
    return _api.getBytes('/admin/students/template');
  }

  Future<BulkImportResult> importStudentsExcel({
    required List<int> bytes,
    required String filename,
  }) async {
    final data = await _api.postMultipartFile(
      '/admin/students/import',
      fieldName: 'file',
      bytes: bytes,
      filename: filename,
    ) as Map<String, dynamic>;
    return BulkImportResult.fromJson(data);
  }
}
