import 'meal.dart';

class WasteLogItem {
  final int? id;
  final int mealItemId;
  final int foodItemId;
  final String foodName;
  final int portionGrams;
  final double preparedPortions;
  final double servedPortions;
  final double wastedPortions;
  final double preparedKg;
  final double consumedKg;
  final double wastedKg;
  final double wastePercentage;

  const WasteLogItem({
    this.id,
    required this.mealItemId,
    required this.foodItemId,
    required this.foodName,
    this.portionGrams = 150,
    required this.preparedPortions,
    required this.servedPortions,
    required this.wastedPortions,
    this.preparedKg = 0,
    this.consumedKg = 0,
    this.wastedKg = 0,
    this.wastePercentage = 0,
  });

  factory WasteLogItem.fromJson(Map<String, dynamic> json) {
    return WasteLogItem(
      id: (json['id'] as num?)?.toInt(),
      mealItemId: (json['meal_item_id'] as num).toInt(),
      foodItemId: (json['food_item_id'] as num).toInt(),
      foodName: json['food_name'] as String? ?? 'Dish',
      portionGrams: (json['portion_grams'] as num?)?.toInt() ?? 150,
      preparedPortions: (json['prepared_portions'] as num?)?.toDouble() ?? 0.0,
      servedPortions: (json['served_portions'] as num?)?.toDouble() ?? 0.0,
      wastedPortions: (json['wasted_portions'] as num?)?.toDouble() ?? 0.0,
      preparedKg: (json['prepared_kg'] as num?)?.toDouble() ?? 0.0,
      consumedKg: (json['consumed_kg'] as num?)?.toDouble() ?? 0.0,
      wastedKg: (json['wasted_kg'] as num?)?.toDouble() ?? 0.0,
      wastePercentage: (json['waste_percentage'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toInputJson() => {
        'meal_item_id': mealItemId,
        'prepared_portions': preparedPortions,
        'served_portions': servedPortions,
        'wasted_portions': wastedPortions,
      };
}

class WasteLog {
  final int? id;
  final int mealId;
  final double preparedPortions;
  final double servedPortions;
  final double wastedPortions;
  final double preparedKg;
  final double consumedKg;
  final double wastedKg;
  final int? actualAttendanceCount;
  final String? notes;
  final String? loggedBy;
  final DateTime? createdAt;
  final List<WasteLogItem> items;
  final Meal? meal;

  const WasteLog({
    this.id,
    required this.mealId,
    required this.preparedPortions,
    required this.servedPortions,
    required this.wastedPortions,
    this.preparedKg = 0.0,
    this.consumedKg = 0.0,
    this.wastedKg = 0.0,
    this.actualAttendanceCount,
    this.notes,
    this.loggedBy,
    this.createdAt,
    this.items = const [],
    this.meal,
  });

  double get wastePercentage {
    if (preparedPortions <= 0) return 0.0;
    return (wastedPortions / preparedPortions) * 100;
  }

  factory WasteLog.fromJson(Map<String, dynamic> json) {
    Meal? mealObj;
    if (json['meals'] != null && json['meals'] is Map<String, dynamic>) {
      mealObj = Meal.fromJson(json['meals'] as Map<String, dynamic>);
    }

    final itemList = (json['items'] as List<dynamic>?)
            ?.map((e) => WasteLogItem.fromJson(e as Map<String, dynamic>))
            .toList() ??
        const [];

    return WasteLog(
      id: (json['id'] as num?)?.toInt(),
      mealId: (json['meal_id'] as num).toInt(),
      preparedPortions:
          (json['prepared_portions'] as num?)?.toDouble() ?? 0.0,
      servedPortions: (json['served_portions'] as num?)?.toDouble() ?? 0.0,
      wastedPortions: (json['wasted_portions'] as num?)?.toDouble() ?? 0.0,
      preparedKg: (json['prepared_kg'] as num?)?.toDouble() ?? 0.0,
      consumedKg: (json['consumed_kg'] as num?)?.toDouble() ?? 0.0,
      wastedKg: (json['wasted_kg'] as num?)?.toDouble() ?? 0.0,
      actualAttendanceCount:
          (json['actual_attendance_count'] as num?)?.toInt(),
      notes: json['notes'] as String?,
      loggedBy: json['logged_by'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      items: itemList,
      meal: mealObj,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'meal_id': mealId,
      'prepared_portions': preparedPortions,
      'served_portions': servedPortions,
      'wasted_portions': wastedPortions,
      'prepared_kg': preparedKg,
      'consumed_kg': consumedKg,
      'wasted_kg': wastedKg,
      'actual_attendance_count': actualAttendanceCount,
      'notes': notes,
      'logged_by': loggedBy,
      if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
    };
  }
}
