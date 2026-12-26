class AdminStudent {
  final String id;
  final String? email;
  final String fullName;
  final String? rollNumber;
  final String? barcodeValue;
  final int? courseId;
  final String? courseCode;
  final String? courseName;
  final int? studyYearId;
  final String? studyYearLabel;
  final bool isActive;
  final DateTime? createdAt;

  const AdminStudent({
    required this.id,
    this.email,
    required this.fullName,
    this.rollNumber,
    this.barcodeValue,
    this.courseId,
    this.courseCode,
    this.courseName,
    this.studyYearId,
    this.studyYearLabel,
    this.isActive = true,
    this.createdAt,
  });

  factory AdminStudent.fromJson(Map<String, dynamic> json) => AdminStudent(
        id: json['id']?.toString() ?? '',
        email: json['email']?.toString(),
        fullName: json['full_name']?.toString() ?? '',
        rollNumber: json['roll_number']?.toString(),
        barcodeValue: json['barcode_value']?.toString(),
        courseId: (json['course_id'] as num?)?.toInt(),
        courseCode: json['course_code']?.toString(),
        courseName: json['course_name']?.toString(),
        studyYearId: (json['study_year_id'] as num?)?.toInt(),
        studyYearLabel: json['study_year_label']?.toString(),
        isActive: json['is_active'] as bool? ?? true,
        createdAt: json['created_at'] != null
            ? DateTime.tryParse(json['created_at'].toString())
            : null,
      );
}

class BulkImportRowError {
  final int rowNumber;
  final String? email;
  final String? rollNumber;
  final String message;

  const BulkImportRowError({
    required this.rowNumber,
    this.email,
    this.rollNumber,
    required this.message,
  });

  factory BulkImportRowError.fromJson(Map<String, dynamic> json) =>
      BulkImportRowError(
        rowNumber: (json['row_number'] as num?)?.toInt() ?? 0,
        email: json['email']?.toString(),
        rollNumber: json['roll_number']?.toString(),
        message: json['message']?.toString() ?? '',
      );
}

class BulkImportResult {
  final int totalRows;
  final int createdCount;
  final int failedCount;
  final List<AdminStudent> created;
  final List<BulkImportRowError> errors;

  const BulkImportResult({
    required this.totalRows,
    required this.createdCount,
    required this.failedCount,
    required this.created,
    required this.errors,
  });

  factory BulkImportResult.fromJson(Map<String, dynamic> json) =>
      BulkImportResult(
        totalRows: (json['total_rows'] as num?)?.toInt() ?? 0,
        createdCount: (json['created_count'] as num?)?.toInt() ?? 0,
        failedCount: (json['failed_count'] as num?)?.toInt() ?? 0,
        created: (json['created'] as List<dynamic>? ?? const [])
            .map((e) => AdminStudent.fromJson(e as Map<String, dynamic>))
            .toList(),
        errors: (json['errors'] as List<dynamic>? ?? const [])
            .map((e) => BulkImportRowError.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
