class StudentMealHistoryEntry {
  final int mealId;
  final String mealDate;
  final String mealType;
  final String menuName;
  final bool declaredWantsAny;
  final List<String> declaredItems;
  final List<String> skippedItems;
  final bool attendedVerified;
  final String? scanStatus;
  final DateTime? scannedAt;
  final String outcome;

  const StudentMealHistoryEntry({
    required this.mealId,
    required this.mealDate,
    required this.mealType,
    required this.menuName,
    required this.declaredWantsAny,
    required this.declaredItems,
    required this.skippedItems,
    required this.attendedVerified,
    this.scanStatus,
    this.scannedAt,
    required this.outcome,
  });

  factory StudentMealHistoryEntry.fromJson(Map<String, dynamic> json) =>
      StudentMealHistoryEntry(
        mealId: (json['meal_id'] as num).toInt(),
        mealDate: json['meal_date']?.toString() ?? '',
        mealType: json['meal_type']?.toString() ?? '',
        menuName: json['menu_name']?.toString() ?? '',
        declaredWantsAny: json['declared_wants_any'] as bool? ?? false,
        declaredItems: (json['declared_items'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        skippedItems: (json['skipped_items'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        attendedVerified: json['attended_verified'] as bool? ?? false,
        scanStatus: json['scan_status']?.toString(),
        scannedAt: json['scanned_at'] != null
            ? DateTime.tryParse(json['scanned_at'].toString())
            : null,
        outcome: json['outcome']?.toString() ?? 'pending',
      );
}

class StudentMealHistory {
  final int totalMeals;
  final int declaredYesCount;
  final int attendedCount;
  final int noShowCount;
  final int walkInCount;
  final double preferenceAccuracyPct;
  final List<StudentMealHistoryEntry> entries;

  const StudentMealHistory({
    required this.totalMeals,
    required this.declaredYesCount,
    required this.attendedCount,
    required this.noShowCount,
    required this.walkInCount,
    required this.preferenceAccuracyPct,
    this.entries = const [],
  });

  factory StudentMealHistory.fromJson(Map<String, dynamic> json) =>
      StudentMealHistory(
        totalMeals: (json['total_meals'] as num?)?.toInt() ?? 0,
        declaredYesCount: (json['declared_yes_count'] as num?)?.toInt() ?? 0,
        attendedCount: (json['attended_count'] as num?)?.toInt() ?? 0,
        noShowCount: (json['no_show_count'] as num?)?.toInt() ?? 0,
        walkInCount: (json['walk_in_count'] as num?)?.toInt() ?? 0,
        preferenceAccuracyPct:
            (json['preference_accuracy_pct'] as num?)?.toDouble() ?? 0.0,
        entries: (json['entries'] as List<dynamic>?)
                ?.map((e) =>
                    StudentMealHistoryEntry.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
      );
}
