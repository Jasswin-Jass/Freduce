class ModelBenchmarkRow {
  final String modelName;
  final double attendanceMae;
  final double attendanceRmse;
  final double attendanceMape;
  final double attendanceR2;
  final double dishMae;
  final double dishRmse;
  final double dishMape;
  final double dishR2;

  const ModelBenchmarkRow({
    required this.modelName,
    required this.attendanceMae,
    required this.attendanceRmse,
    required this.attendanceMape,
    required this.attendanceR2,
    required this.dishMae,
    required this.dishRmse,
    required this.dishMape,
    required this.dishR2,
  });

  factory ModelBenchmarkRow.fromJson(Map<String, dynamic> json) =>
      ModelBenchmarkRow(
        modelName: json['model_name']?.toString() ?? '',
        attendanceMae: (json['attendance_mae'] as num?)?.toDouble() ?? 0.0,
        attendanceRmse: (json['attendance_rmse'] as num?)?.toDouble() ?? 0.0,
        attendanceMape: (json['attendance_mape'] as num?)?.toDouble() ?? 0.0,
        attendanceR2: (json['attendance_r2'] as num?)?.toDouble() ?? 0.0,
        dishMae: (json['dish_mae'] as num?)?.toDouble() ?? 0.0,
        dishRmse: (json['dish_rmse'] as num?)?.toDouble() ?? 0.0,
        dishMape: (json['dish_mape'] as num?)?.toDouble() ?? 0.0,
        dishR2: (json['dish_r2'] as num?)?.toDouble() ?? 0.0,
      );
}

class MLMetrics {
  final String championVersion;
  final String modelType;
  final String datasetSource;
  final int trainingRowsMeals;
  final int trainingRowsDishes;
  final int holdoutRowsMeals;
  final int holdoutRowsDishes;
  final double attendanceMae;
  final double attendanceRmse;
  final double attendanceMape;
  final double attendanceR2;
  final double dishMae;
  final double dishRmse;
  final double dishMape;
  final double dishR2;
  final double baselineAttendanceMae;
  final double baselineDishMae;
  final double attendanceMaeImprovementPct;
  final double dishMaeImprovementPct;
  final List<ModelBenchmarkRow> benchmarks;
  final Map<String, double> attendanceFeatureImportances;
  final Map<String, double> dishFeatureImportances;
  final Map<String, dynamic> liveEvaluation;

  const MLMetrics({
    required this.championVersion,
    required this.modelType,
    required this.datasetSource,
    required this.trainingRowsMeals,
    required this.trainingRowsDishes,
    required this.holdoutRowsMeals,
    required this.holdoutRowsDishes,
    required this.attendanceMae,
    required this.attendanceRmse,
    required this.attendanceMape,
    required this.attendanceR2,
    required this.dishMae,
    required this.dishRmse,
    required this.dishMape,
    required this.dishR2,
    required this.baselineAttendanceMae,
    required this.baselineDishMae,
    required this.attendanceMaeImprovementPct,
    required this.dishMaeImprovementPct,
    this.benchmarks = const [],
    this.attendanceFeatureImportances = const {},
    this.dishFeatureImportances = const {},
    this.liveEvaluation = const {},
  });

  factory MLMetrics.fromJson(Map<String, dynamic> json) {
    Map<String, double> parseImp(dynamic raw) {
      if (raw is! Map) return const {};
      return raw.map((k, v) => MapEntry(k.toString(), (v as num).toDouble()));
    }

    return MLMetrics(
      championVersion: json['champion_version']?.toString() ?? '',
      modelType: json['model_type']?.toString() ?? '',
      datasetSource: json['dataset_source']?.toString() ?? '',
      trainingRowsMeals: (json['training_rows_meals'] as num?)?.toInt() ?? 0,
      trainingRowsDishes: (json['training_rows_dishes'] as num?)?.toInt() ?? 0,
      holdoutRowsMeals: (json['holdout_rows_meals'] as num?)?.toInt() ?? 0,
      holdoutRowsDishes: (json['holdout_rows_dishes'] as num?)?.toInt() ?? 0,
      attendanceMae: (json['attendance_mae'] as num?)?.toDouble() ?? 0.0,
      attendanceRmse: (json['attendance_rmse'] as num?)?.toDouble() ?? 0.0,
      attendanceMape: (json['attendance_mape'] as num?)?.toDouble() ?? 0.0,
      attendanceR2: (json['attendance_r2'] as num?)?.toDouble() ?? 0.0,
      dishMae: (json['dish_mae'] as num?)?.toDouble() ?? 0.0,
      dishRmse: (json['dish_rmse'] as num?)?.toDouble() ?? 0.0,
      dishMape: (json['dish_mape'] as num?)?.toDouble() ?? 0.0,
      dishR2: (json['dish_r2'] as num?)?.toDouble() ?? 0.0,
      baselineAttendanceMae:
          (json['baseline_attendance_mae'] as num?)?.toDouble() ?? 0.0,
      baselineDishMae: (json['baseline_dish_mae'] as num?)?.toDouble() ?? 0.0,
      attendanceMaeImprovementPct:
          (json['attendance_mae_improvement_pct'] as num?)?.toDouble() ?? 0.0,
      dishMaeImprovementPct:
          (json['dish_mae_improvement_pct'] as num?)?.toDouble() ?? 0.0,
      benchmarks: (json['benchmarks'] as List<dynamic>?)
              ?.map((e) => ModelBenchmarkRow.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      attendanceFeatureImportances:
          parseImp(json['attendance_feature_importances']),
      dishFeatureImportances: parseImp(json['dish_feature_importances']),
      liveEvaluation:
          (json['live_evaluation'] as Map<String, dynamic>?) ?? const {},
    );
  }
}

class SimulateDishResult {
  final int foodItemId;
  final String foodName;
  final String category;
  final int portionGrams;
  final double expectedPortions;
  final int recommendedPortions;
  final double recommendedKg;
  final double takeRatePct;

  const SimulateDishResult({
    required this.foodItemId,
    required this.foodName,
    required this.category,
    required this.portionGrams,
    required this.expectedPortions,
    required this.recommendedPortions,
    required this.recommendedKg,
    required this.takeRatePct,
  });

  factory SimulateDishResult.fromJson(Map<String, dynamic> json) =>
      SimulateDishResult(
        foodItemId: (json['food_item_id'] as num).toInt(),
        foodName: json['food_name']?.toString() ?? '',
        category: json['category']?.toString() ?? '',
        portionGrams: (json['portion_grams'] as num?)?.toInt() ?? 0,
        expectedPortions: (json['expected_portions'] as num?)?.toDouble() ?? 0.0,
        recommendedPortions:
            (json['recommended_portions'] as num?)?.toInt() ?? 0,
        recommendedKg: (json['recommended_kg'] as num?)?.toDouble() ?? 0.0,
        takeRatePct: (json['take_rate_pct'] as num?)?.toDouble() ?? 0.0,
      );
}

class SimulateForecastResult {
  final String mealDate;
  final String mealType;
  final int expectedAttendance;
  final int expectedAttendanceP85;
  final double safetyBlend;
  final String modelVersion;
  final List<String> explanationFactors;
  final List<SimulateDishResult> dishes;

  const SimulateForecastResult({
    required this.mealDate,
    required this.mealType,
    required this.expectedAttendance,
    required this.expectedAttendanceP85,
    required this.safetyBlend,
    required this.modelVersion,
    this.explanationFactors = const [],
    this.dishes = const [],
  });

  factory SimulateForecastResult.fromJson(Map<String, dynamic> json) =>
      SimulateForecastResult(
        mealDate: json['meal_date']?.toString() ?? '',
        mealType: json['meal_type']?.toString() ?? '',
        expectedAttendance:
            (json['expected_attendance'] as num?)?.toInt() ?? 0,
        expectedAttendanceP85:
            (json['expected_attendance_p85'] as num?)?.toInt() ?? 0,
        safetyBlend: (json['safety_blend'] as num?)?.toDouble() ?? 0.35,
        modelVersion: json['model_version']?.toString() ?? '',
        explanationFactors: (json['explanation_factors'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        dishes: (json['dishes'] as List<dynamic>?)
                ?.map((e) =>
                    SimulateDishResult.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
      );
}
