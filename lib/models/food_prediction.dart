class FoodPrediction {
  final int foodItemId;
  final String foodName;
  final String category;
  final double portionGrams;
  final int confirmedWantCount;
  final double historicalNoShowRate;
  final double expectedDemand;
  final double p85UpperDemand;
  final int safetyMarginPortions;
  final int recommendedPortions;
  final double recommendedGrams;
  final String predictionMode; // 'ml' or 'heuristic'
  final String modelVersion;
  final double confidenceScore;
  final double historicalTakeRate;
  final double historicalWasteRate;
  final List<String> explanationFactors;

  const FoodPrediction({
    required this.foodItemId,
    required this.foodName,
    this.category = 'curry',
    required this.portionGrams,
    required this.confirmedWantCount,
    required this.historicalNoShowRate,
    required this.expectedDemand,
    this.p85UpperDemand = 0.0,
    this.safetyMarginPortions = 0,
    required this.recommendedPortions,
    required this.recommendedGrams,
    this.predictionMode = 'heuristic',
    this.modelVersion = 'heuristic-v1',
    this.confidenceScore = 0.0,
    this.historicalTakeRate = 0.0,
    this.historicalWasteRate = 0.0,
    this.explanationFactors = const [],
  });

  bool get hasHistoricalData => historicalNoShowRate > 0;
  bool get isMlPrediction => predictionMode == 'ml';

  String get formattedQuantity {
    if (recommendedGrams >= 1000) {
      final kg = recommendedGrams / 1000;
      String text = kg.toStringAsFixed(2);
      if (text.contains('.')) {
        text = text.replaceAll(RegExp(r'0*$'), '').replaceAll(RegExp(r'\.$'), '');
      }
      return '$text kg';
    } else {
      return '${recommendedGrams.toStringAsFixed(0)} g';
    }
  }

  factory FoodPrediction.fromJson(Map<String, dynamic> json) {
    return FoodPrediction(
      foodItemId: (json['food_item_id'] as num).toInt(),
      foodName: json['food_name'] as String? ?? '',
      category: json['category'] as String? ?? 'curry',
      portionGrams: (json['portion_grams'] as num?)?.toDouble() ?? 0.0,
      confirmedWantCount: (json['confirmed_want_count'] as num?)?.toInt() ?? 0,
      historicalNoShowRate:
          (json['historical_no_show_rate'] as num?)?.toDouble() ?? 0.0,
      expectedDemand: (json['expected_demand'] as num?)?.toDouble() ?? 0.0,
      p85UpperDemand: (json['p85_upper_demand'] as num?)?.toDouble() ?? 0.0,
      safetyMarginPortions:
          (json['safety_margin_portions'] as num?)?.toInt() ?? 0,
      recommendedPortions:
          (json['recommended_portions'] as num?)?.toInt() ?? 0,
      recommendedGrams:
          (json['recommended_grams'] as num?)?.toDouble() ?? 0.0,
      predictionMode: json['prediction_mode'] as String? ?? 'heuristic',
      modelVersion: json['model_version'] as String? ?? 'heuristic-v1',
      confidenceScore: (json['confidence_score'] as num?)?.toDouble() ?? 0.0,
      historicalTakeRate:
          (json['historical_take_rate'] as num?)?.toDouble() ?? 0.0,
      historicalWasteRate:
          (json['historical_waste_rate'] as num?)?.toDouble() ?? 0.0,
      explanationFactors: (json['explanation_factors'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'food_item_id': foodItemId,
      'food_name': foodName,
      'category': category,
      'portion_grams': portionGrams,
      'confirmed_want_count': confirmedWantCount,
      'historical_no_show_rate': historicalNoShowRate,
      'expected_demand': expectedDemand,
      'p85_upper_demand': p85UpperDemand,
      'safety_margin_portions': safetyMarginPortions,
      'recommended_portions': recommendedPortions,
      'recommended_grams': recommendedGrams,
      'prediction_mode': predictionMode,
      'model_version': modelVersion,
      'confidence_score': confidenceScore,
      'historical_take_rate': historicalTakeRate,
      'historical_waste_rate': historicalWasteRate,
      'explanation_factors': explanationFactors,
    };
  }
}

class MealForecast {
  final int mealId;
  final String mealDate;
  final String mealType;
  final String menuName;
  final int totalEnrolledStudents;
  final int declaredYesStudents;
  final int declaredResponseCount;
  final int expectedAttendance;
  final int expectedAttendanceP85;
  final double safetyBlend;
  final String calendarContext;
  final String predictionMode;
  final String modelVersion;
  final double confidenceScore;
  final List<String> explanationFactors;
  final List<FoodPrediction> dishes;

  const MealForecast({
    required this.mealId,
    required this.mealDate,
    required this.mealType,
    required this.menuName,
    required this.totalEnrolledStudents,
    required this.declaredYesStudents,
    required this.declaredResponseCount,
    required this.expectedAttendance,
    required this.expectedAttendanceP85,
    required this.safetyBlend,
    required this.calendarContext,
    required this.predictionMode,
    required this.modelVersion,
    required this.confidenceScore,
    this.explanationFactors = const [],
    this.dishes = const [],
  });

  factory MealForecast.fromJson(Map<String, dynamic> json) {
    return MealForecast(
      mealId: (json['meal_id'] as num).toInt(),
      mealDate: json['meal_date'] as String? ?? '',
      mealType: json['meal_type'] as String? ?? '',
      menuName: json['menu_name'] as String? ?? '',
      totalEnrolledStudents:
          (json['total_enrolled_students'] as num?)?.toInt() ?? 800,
      declaredYesStudents:
          (json['declared_yes_students'] as num?)?.toInt() ?? 0,
      declaredResponseCount:
          (json['declared_response_count'] as num?)?.toInt() ?? 0,
      expectedAttendance:
          (json['expected_attendance'] as num?)?.toInt() ?? 0,
      expectedAttendanceP85:
          (json['expected_attendance_p85'] as num?)?.toInt() ?? 0,
      safetyBlend: (json['safety_blend'] as num?)?.toDouble() ?? 0.35,
      calendarContext: json['calendar_context'] as String? ?? 'Regular Day',
      predictionMode: json['prediction_mode'] as String? ?? 'ml',
      modelVersion: json['model_version'] as String? ?? '',
      confidenceScore: (json['confidence_score'] as num?)?.toDouble() ?? 0.0,
      explanationFactors: (json['explanation_factors'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      dishes: (json['dishes'] as List<dynamic>?)
              ?.map((e) => FoodPrediction.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );
  }
}
