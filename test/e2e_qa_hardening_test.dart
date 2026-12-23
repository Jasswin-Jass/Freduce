import 'package:flutter_test/flutter_test.dart';
import 'package:foodwaste_reduction/core/network/api_client.dart';
import 'package:foodwaste_reduction/core/utils/error_handler.dart';
import 'package:foodwaste_reduction/core/utils/validators.dart';
import 'package:foodwaste_reduction/models/actionable_meal_group.dart';
import 'package:foodwaste_reduction/models/food_prediction.dart';
import 'package:foodwaste_reduction/models/meal.dart';
import 'package:foodwaste_reduction/models/meal_edit_data.dart';
import 'package:foodwaste_reduction/models/profile.dart';

void main() {
  group('Phase I QA - 1. Authentication & Dynamic Roll Validation', () {
    test('Validates roll number format across dynamic course codes', () {
      expect(Validators.validateRollNumber('25BCM539'), isNull);
      expect(Validators.validateRollNumber('25BDS214'), isNull);
      expect(Validators.validateRollNumber('25BIT421'), isNull);
      expect(Validators.validateRollNumber('24BCT101'), isNull);
      expect(Validators.validateRollNumber('25CSE101'), isNull);

      expect(Validators.validateRollNumber(''), isNotNull);
      expect(Validators.validateRollNumber('12345'), isNotNull);
      expect(Validators.validateRollNumber('2BCM539'), isNotNull);
      expect(Validators.validateRollNumber('25BCM53'), isNotNull);
    });

    test('Validates roll number course code matches selected course', () {
      expect(
        Validators.validateCourseMatch(
          rollNumber: '25BCM539',
          selectedCourseCode: 'BCM',
        ),
        isNull,
      );
      expect(
        Validators.validateCourseMatch(
          rollNumber: '25CSE101',
          selectedCourseCode: 'cse',
        ),
        isNull,
      );
      expect(
        Validators.validateCourseMatch(
          rollNumber: '25BCM539',
          selectedCourseCode: 'BDS',
        ),
        contains('does not match'),
      );
    });

    test('Profile effectiveBarcode defaults to rollNumber for ID card scanning', () {
      const p = Profile(
        id: 'u1',
        fullName: 'Karthik',
        role: 'student',
        rollNumber: '25BCM539',
      );
      expect(p.effectiveBarcode, '25BCM539');
    });
  });

  group('Phase I QA - 2. Waste Logging Portions Math Validation', () {
    test('Rejects when served + wasted > prepared', () {
      final error = Validators.validateWastePortions(
        prepared: 100,
        served: 95,
        wasted: 10,
        attendance: 90,
      );
      expect(error, contains('exceed prepared'));
    });

    test('Accepts valid portion balance', () {
      expect(
        Validators.validateWastePortions(
          prepared: 100,
          served: 90,
          wasted: 10,
          attendance: 88,
        ),
        isNull,
      );
    });
  });

  group('Phase I QA - 3. Response Deadline & Kolkata Timezone Transitions', () {
    test('Identifies deadline boundaries accurately', () {
      final now = DateTime.now();
      final pastMeal = Meal(
        id: 1,
        mealDate: '2026-10-01',
        mealType: 'lunch',
        menuName: 'Lunch',
        responseDeadline: now.subtract(const Duration(seconds: 1)),
      );
      expect(pastMeal.isDeadlinePassed, isTrue);

      final futureMeal = Meal(
        id: 2,
        mealDate: '2026-10-01',
        mealType: 'lunch',
        menuName: 'Lunch',
        responseDeadline: now.add(const Duration(minutes: 5)),
      );
      expect(futureMeal.isDeadlinePassed, isFalse);
    });

    test('Handles month-end and year-end date formatting', () {
      final oct31Group = ActionableMealGroup(
        mealDate: '2026-10-31',
        date: DateTime.utc(2026, 10, 31),
        meals: const [],
        isActionable: true,
      );
      expect(oct31Group.formatDisplayDate(), contains('October 31'));

      final dec31Group = ActionableMealGroup(
        mealDate: '2026-12-31',
        date: DateTime.utc(2026, 12, 31),
        meals: const [],
        isActionable: true,
      );
      expect(dec31Group.formatDisplayDate(), contains('December 31'));
    });
  });

  group('Phase I QA - 4. ML Prediction Model Serialization', () {
    test('Deserializes ML FoodPrediction with quantile safety margin & factors', () {
      final prediction = FoodPrediction.fromJson({
        'food_item_id': 10,
        'food_name': 'Rice',
        'category': 'staple',
        'portion_grams': 240.0,
        'confirmed_want_count': 610,
        'historical_no_show_rate': 0.08,
        'expected_demand': 640.5,
        'p85_upper_demand': 660.0,
        'safety_margin_portions': 10,
        'recommended_portions': 650,
        'recommended_grams': 156000.0,
        'prediction_mode': 'ml',
        'model_version': 'freduce-ml-v1',
        'confidence_score': 0.93,
        'explanation_factors': ['Friday lunch pattern'],
      });

      expect(prediction.isMlPrediction, isTrue);
      expect(prediction.safetyMarginPortions, 10);
      expect(prediction.formattedQuantity, '156 kg');
      expect(prediction.explanationFactors, isNotEmpty);
    });
  });

  group('Phase I QA - 5. Menu Lock Rules & FastAPI Error Handling', () {
    test('Locks meal menu when waste log exists', () {
      const meal = Meal(
        id: 1,
        mealDate: '2026-09-28',
        mealType: 'dinner',
        menuName: 'Dinner',
      );
      final editData = MealEditData(
        meal: meal,
        items: const [],
        hasWasteLog: true,
        isPastMeal: true,
      );
      expect(editData.isLocked, isTrue);
    });

    test('Translates FastAPI ApiException cleanly', () {
      const exc = ApiException(
        statusCode: 409,
        message: 'A meal of this type already exists on this date.',
      );
      expect(
        ErrorHandler.getFriendlyErrorMessage(exc),
        contains('already exists'),
      );
    });

    test('Translates network connectivity exceptions cleanly', () {
      final msg = ErrorHandler.getFriendlyErrorMessage(
        Exception('ClientException: SocketException: Connection refused'),
      );
      expect(msg, contains('Cannot reach FReduce server'));
    });
  });
}
