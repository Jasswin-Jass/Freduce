class ScannedStudentInfo {
  final String userId;
  final String fullName;
  final String? rollNumber;
  final String? courseCode;
  final String? studyYearLabel;

  const ScannedStudentInfo({
    required this.userId,
    required this.fullName,
    this.rollNumber,
    this.courseCode,
    this.studyYearLabel,
  });

  factory ScannedStudentInfo.fromJson(Map<String, dynamic> json) =>
      ScannedStudentInfo(
        userId: json['user_id']?.toString() ?? '',
        fullName: json['full_name']?.toString() ?? '',
        rollNumber: json['roll_number']?.toString(),
        courseCode: json['course_code']?.toString(),
        studyYearLabel: json['study_year_label']?.toString(),
      );
}

class BarcodeScanResponse {
  final int scanId;
  final int mealId;
  final bool alreadyScanned;
  final String scanStatus;
  final String scanSource;
  final DateTime scannedAt;
  final ScannedStudentInfo student;
  final List<String> declaredItems;
  final int liveAttendanceCount;
  final String message;

  const BarcodeScanResponse({
    required this.scanId,
    required this.mealId,
    required this.alreadyScanned,
    required this.scanStatus,
    required this.scanSource,
    required this.scannedAt,
    required this.student,
    required this.declaredItems,
    required this.liveAttendanceCount,
    required this.message,
  });

  factory BarcodeScanResponse.fromJson(Map<String, dynamic> json) =>
      BarcodeScanResponse(
        scanId: (json['scan_id'] as num).toInt(),
        mealId: (json['meal_id'] as num).toInt(),
        alreadyScanned: json['already_scanned'] as bool? ?? false,
        scanStatus: json['scan_status'] as String? ?? '',
        scanSource: json['scan_source'] as String? ?? 'hid_scanner',
        scannedAt: DateTime.tryParse(json['scanned_at'].toString()) ?? DateTime.now(),
        student: ScannedStudentInfo.fromJson(json['student'] as Map<String, dynamic>),
        declaredItems: (json['declared_items'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        liveAttendanceCount: (json['live_attendance_count'] as num?)?.toInt() ?? 0,
        message: json['message'] as String? ?? '',
      );
}

class AttendanceScanEntry {
  final int id;
  final String userId;
  final String fullName;
  final String? rollNumber;
  final String barcodeValue;
  final String scanStatus;
  final String scanSource;
  final DateTime scannedAt;

  const AttendanceScanEntry({
    required this.id,
    required this.userId,
    required this.fullName,
    this.rollNumber,
    required this.barcodeValue,
    required this.scanStatus,
    required this.scanSource,
    required this.scannedAt,
  });

  factory AttendanceScanEntry.fromJson(Map<String, dynamic> json) =>
      AttendanceScanEntry(
        id: (json['id'] as num).toInt(),
        userId: json['user_id']?.toString() ?? '',
        fullName: json['full_name']?.toString() ?? '',
        rollNumber: json['roll_number']?.toString(),
        barcodeValue: json['barcode_value']?.toString() ?? '',
        scanStatus: json['scan_status']?.toString() ?? '',
        scanSource: json['scan_source']?.toString() ?? '',
        scannedAt: DateTime.tryParse(json['scanned_at'].toString()) ?? DateTime.now(),
      );
}

class MealAttendanceSummary {
  final int mealId;
  final String mealDate;
  final String mealType;
  final String menuName;
  final int totalEnrolledStudents;
  final int declaredYesStudents;
  final int declaredNoStudents;
  final int totalScanned;
  final int declaredYesAttended;
  final int declaredNoWalkin;
  final int unannouncedWalkin;
  final int noShowCount;
  final double preferenceAccuracyPct;
  final List<AttendanceScanEntry> recentScans;

  const MealAttendanceSummary({
    required this.mealId,
    required this.mealDate,
    required this.mealType,
    required this.menuName,
    required this.totalEnrolledStudents,
    required this.declaredYesStudents,
    required this.declaredNoStudents,
    required this.totalScanned,
    required this.declaredYesAttended,
    required this.declaredNoWalkin,
    required this.unannouncedWalkin,
    required this.noShowCount,
    required this.preferenceAccuracyPct,
    this.recentScans = const [],
  });

  factory MealAttendanceSummary.fromJson(Map<String, dynamic> json) =>
      MealAttendanceSummary(
        mealId: (json['meal_id'] as num).toInt(),
        mealDate: json['meal_date']?.toString() ?? '',
        mealType: json['meal_type']?.toString() ?? '',
        menuName: json['menu_name']?.toString() ?? '',
        totalEnrolledStudents:
            (json['total_enrolled_students'] as num?)?.toInt() ?? 800,
        declaredYesStudents:
            (json['declared_yes_students'] as num?)?.toInt() ?? 0,
        declaredNoStudents:
            (json['declared_no_students'] as num?)?.toInt() ?? 0,
        totalScanned: (json['total_scanned'] as num?)?.toInt() ?? 0,
        declaredYesAttended:
            (json['declared_yes_attended'] as num?)?.toInt() ?? 0,
        declaredNoWalkin: (json['declared_no_walkin'] as num?)?.toInt() ?? 0,
        unannouncedWalkin:
            (json['unannounced_walkin'] as num?)?.toInt() ?? 0,
        noShowCount: (json['no_show_count'] as num?)?.toInt() ?? 0,
        preferenceAccuracyPct:
            (json['preference_accuracy_pct'] as num?)?.toDouble() ?? 0.0,
        recentScans: (json['recent_scans'] as List<dynamic>?)
                ?.map((e) => AttendanceScanEntry.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
      );
}
