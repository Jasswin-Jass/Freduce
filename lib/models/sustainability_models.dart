class DishWasteStat {
  final int foodItemId;
  final String foodName;
  final String category;
  final int mealsServed;
  final double preparedKg;
  final double consumedKg;
  final double wastedKg;
  final double wastePercentage;

  const DishWasteStat({
    required this.foodItemId,
    required this.foodName,
    required this.category,
    required this.mealsServed,
    required this.preparedKg,
    required this.consumedKg,
    required this.wastedKg,
    required this.wastePercentage,
  });

  factory DishWasteStat.fromJson(Map<String, dynamic> json) => DishWasteStat(
        foodItemId: (json['food_item_id'] as num).toInt(),
        foodName: json['food_name']?.toString() ?? '',
        category: json['category']?.toString() ?? '',
        mealsServed: (json['meals_served'] as num?)?.toInt() ?? 0,
        preparedKg: (json['prepared_kg'] as num?)?.toDouble() ?? 0.0,
        consumedKg: (json['consumed_kg'] as num?)?.toDouble() ?? 0.0,
        wastedKg: (json['wasted_kg'] as num?)?.toDouble() ?? 0.0,
        wastePercentage: (json['waste_percentage'] as num?)?.toDouble() ?? 0.0,
      );
}

class SustainabilityImpact {
  final int days;
  final int totalMealsLogged;
  final double totalPreparedKg;
  final double totalConsumedKg;
  final double totalWastedKg;
  final double overallWastePct;
  final double estimatedCostWastedInr;
  final double estimatedWaterWastedLiters;
  final double estimatedCo2WastedKg;
  final double? avgAttendanceMae;
  final double? avgDishMae;
  final List<DishWasteStat> dishBreakdown;

  const SustainabilityImpact({
    required this.days,
    required this.totalMealsLogged,
    required this.totalPreparedKg,
    required this.totalConsumedKg,
    required this.totalWastedKg,
    required this.overallWastePct,
    required this.estimatedCostWastedInr,
    required this.estimatedWaterWastedLiters,
    required this.estimatedCo2WastedKg,
    this.avgAttendanceMae,
    this.avgDishMae,
    this.dishBreakdown = const [],
  });

  factory SustainabilityImpact.fromJson(Map<String, dynamic> json) =>
      SustainabilityImpact(
        days: (json['days'] as num?)?.toInt() ?? 30,
        totalMealsLogged: (json['total_meals_logged'] as num?)?.toInt() ?? 0,
        totalPreparedKg: (json['total_prepared_kg'] as num?)?.toDouble() ?? 0.0,
        totalConsumedKg: (json['total_consumed_kg'] as num?)?.toDouble() ?? 0.0,
        totalWastedKg: (json['total_wasted_kg'] as num?)?.toDouble() ?? 0.0,
        overallWastePct: (json['overall_waste_pct'] as num?)?.toDouble() ?? 0.0,
        estimatedCostWastedInr:
            (json['estimated_cost_wasted_inr'] as num?)?.toDouble() ?? 0.0,
        estimatedWaterWastedLiters:
            (json['estimated_water_wasted_liters'] as num?)?.toDouble() ?? 0.0,
        estimatedCo2WastedKg:
            (json['estimated_co2_wasted_kg'] as num?)?.toDouble() ?? 0.0,
        avgAttendanceMae: (json['avg_attendance_mae'] as num?)?.toDouble(),
        avgDishMae: (json['avg_dish_mae'] as num?)?.toDouble(),
        dishBreakdown: (json['dish_breakdown'] as List<dynamic>?)
                ?.map((e) => DishWasteStat.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
      );
}
