class Hostel {
  final int id;
  final String collegeName;
  final String hostelName;
  final String hostelCode;
  final int totalEnrolledStudents;
  final double defaultSafetyMarginPct;
  final String timezone;

  const Hostel({
    required this.id,
    required this.collegeName,
    required this.hostelName,
    required this.hostelCode,
    this.totalEnrolledStudents = 800,
    this.defaultSafetyMarginPct = 0.05,
    this.timezone = 'Asia/Kolkata',
  });

  String get displayLabel => '$hostelName ($hostelCode)';

  String get fullDisplayLabel => collegeName.isNotEmpty
      ? '$hostelName ($hostelCode) - $collegeName'
      : displayLabel;

  factory Hostel.fromJson(Map<String, dynamic> json) {
    return Hostel(
      id: (json['id'] as num).toInt(),
      collegeName: json['college_name']?.toString() ?? '',
      hostelName: json['hostel_name']?.toString() ?? '',
      hostelCode: json['hostel_code']?.toString() ?? '',
      totalEnrolledStudents:
          (json['total_enrolled_students'] as num?)?.toInt() ?? 800,
      defaultSafetyMarginPct:
          (json['default_safety_margin_pct'] as num?)?.toDouble() ?? 0.05,
      timezone: json['timezone']?.toString() ?? 'Asia/Kolkata',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'college_name': collegeName,
      'hostel_name': hostelName,
      'hostel_code': hostelCode,
      'total_enrolled_students': totalEnrolledStudents,
      'default_safety_margin_pct': defaultSafetyMarginPct,
      'timezone': timezone,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Hostel && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
