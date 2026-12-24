import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/error_handler.dart';
import '../../models/course.dart';
import '../../models/study_year.dart';
import '../../models/waste_log.dart';
import '../../providers/dashboard_provider.dart';
import '../../providers/meal_provider.dart';
import '../../providers/profile_provider.dart';
import '../../widgets/course_year_demand_card.dart';
import '../../widgets/course_year_filter.dart';
import '../../widgets/error_view.dart';
import '../../widgets/food_demand_card.dart';
import '../../widgets/food_prediction_card.dart';
import '../../widgets/loading_view.dart';

class MealDetailScreen extends ConsumerStatefulWidget {
  final int mealId;

  const MealDetailScreen({super.key, required this.mealId});

  @override
  ConsumerState<MealDetailScreen> createState() => _MealDetailScreenState();
}

class _MealDetailScreenState extends ConsumerState<MealDetailScreen> {
  int? _selectedCourseId;
  int? _selectedStudyYearId;

  bool get _isFiltered =>
      _selectedCourseId != null || _selectedStudyYearId != null;

  String _getScopeLabel(
    List<Course>? courses,
    List<StudyYear>? studyYears,
  ) {
    String courseName = 'All Courses';
    if (_selectedCourseId != null && courses != null) {
      final match = courses.where((c) => c.id == _selectedCourseId).firstOrNull;
      if (match != null) {
        courseName = match.code;
      }
    }

    String yearName = 'All Years';
    if (_selectedStudyYearId != null && studyYears != null) {
      final match =
          studyYears.where((y) => y.id == _selectedStudyYearId).firstOrNull;
      if (match != null) {
        yearName = match.label;
      }
    }

    return '$courseName • $yearName';
  }

  void _refreshData() {
    ref.invalidate(mealDetailProvider(widget.mealId));
    ref.invalidate(foodPredictionProvider(widget.mealId));
    ref.invalidate(mealForecastProvider(widget.mealId));
    ref.invalidate(mealWasteLogProvider(widget.mealId));
    if (_isFiltered) {
      ref.invalidate(
        courseYearDemandProvider(
          CourseYearDemandFilter(
            mealId: widget.mealId,
            courseId: _selectedCourseId,
            studyYearId: _selectedStudyYearId,
          ),
        ),
      );
    } else {
      ref.invalidate(mealFoodDemandProvider(widget.mealId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final mealAsync = ref.watch(mealDetailProvider(widget.mealId));
    final coursesAsync = ref.watch(coursesListProvider);
    final studyYearsAsync = ref.watch(studyYearsListProvider);
    final wasteLogAsync = ref.watch(mealWasteLogProvider(widget.mealId));

    final courses = coursesAsync.asData?.value;
    final studyYears = studyYearsAsync.asData?.value;
    final scopeLabel = _getScopeLabel(courses, studyYears);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Demand & ML Forecast'),
        actions: [
          IconButton(
            icon: const Icon(Icons.barcode_reader),
            tooltip: 'Scan ID Barcode',
            onPressed: () => context.push('/admin/scan/${widget.mealId}'),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh All',
            onPressed: _refreshData,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          _refreshData();
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Meal Info Header
              mealAsync.when(
                data: (meal) {
                  if (meal == null) {
                    return const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16.0),
                        child: Text('Meal not found'),
                      ),
                    );
                  }
                  final foodItemsSummary = meal.mealItems.isNotEmpty
                      ? meal.mealItems
                          .map((item) => item.foodItem?.name ?? 'Item')
                          .join(' + ')
                      : meal.menuName;

                  return Card(
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: AppTheme.softSage,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  meal.iconData,
                                  size: 26,
                                  color: AppTheme.forestGreen,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      meal.displayName,
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.inkPrimary,
                                      ),
                                    ),
                                    if (meal.menuName.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        meal.menuName,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          color: AppTheme.inkSecondary,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (foodItemsSummary.isNotEmpty &&
                              foodItemsSummary != meal.menuName) ...[
                            const Divider(height: 20),
                            Text(
                              foodItemsSummary,
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.grey.shade800,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
                loading: () => const Card(
                  child: Padding(
                    padding: EdgeInsets.all(20.0),
                    child: LoadingView(message: 'Loading meal info...'),
                  ),
                ),
                error: (e, s) => ErrorView(
                  message: ErrorHandler.getFriendlyErrorMessage(e),
                  onRetry: () => ref.invalidate(mealDetailProvider(widget.mealId)),
                ),
              ),

              const SizedBox(height: 16),

              // Filter Dropdown Widget
              CourseYearFilterWidget(
                coursesAsync: coursesAsync,
                studyYearsAsync: studyYearsAsync,
                selectedCourseId: _selectedCourseId,
                selectedStudyYearId: _selectedStudyYearId,
                onCourseChanged: (val) {
                  setState(() {
                    _selectedCourseId = val;
                  });
                },
                onStudyYearChanged: (val) {
                  setState(() {
                    _selectedStudyYearId = val;
                  });
                },
              ),

              const SizedBox(height: 20),

              // Section 1: Food Demand (Filtered/Overall)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'FOOD DEMAND',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.7,
                            color: AppTheme.inkSecondary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          scopeLabel,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _isFiltered
                          ? const Color(0xFFEFF6FF)
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _isFiltered
                            ? const Color(0xFFBFDBFE)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _isFiltered
                              ? Icons.filter_alt_rounded
                              : Icons.public_rounded,
                          size: 14,
                          color: _isFiltered
                              ? const Color(0xFF1D4ED8)
                              : const Color(0xFF475569),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _isFiltered ? 'Filtered' : 'Overall',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _isFiltered
                                ? const Color(0xFF1D4ED8)
                                : const Color(0xFF475569),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Demand List (Filtered vs Overall)
              if (!_isFiltered)
                _buildOverallDemandList(ref)
              else
                _buildFilteredDemandList(ref, scopeLabel),

              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 16),

              // Section 2: Explainable Food Preparation Recommendation
              const Text(
                'SUGGESTED COOKING AMOUNT',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.7,
                  color: AppTheme.inkSecondary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Suggested amount to cook based on student responses and past turnout.',
                style: TextStyle(
                  fontSize: 14,
                  color: AppTheme.inkSecondary,
                ),
              ),
              const SizedBox(height: 14),

              _buildPredictionList(ref),

              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 16),

              // Section 3: Meal Waste Record
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'MEAL WASTE RECORD',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.7,
                      color: AppTheme.inkSecondary,
                    ),
                  ),
                  wasteLogAsync.when(
                    data: (log) => log != null
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.softSage,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: AppTheme.sageGreen.withValues(alpha: 0.5),
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 14,
                                  color: AppTheme.forestGreen,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Saved',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.forestGreen,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : const SizedBox.shrink(),
                    loading: () => const SizedBox.shrink(),
                    error: (e, s) => const SizedBox.shrink(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildWasteStatusCard(wasteLogAsync),

              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWasteStatusCard(AsyncValue<WasteLog?> wasteLogAsync) {
    return wasteLogAsync.when(
      data: (log) {
        if (log != null) {
          return Card(
            color: const Color(0xFFF8FAFC),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Text(
                        'Prepared: ${log.preparedPortions.toInt()}',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.inkPrimary,
                        ),
                      ),
                      Text(
                        'Served: ${log.servedPortions.toInt()}',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.forestGreen,
                        ),
                      ),
                      Text(
                        'Wasted: ${log.wastedPortions.toInt()}',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.terracotta,
                        ),
                      ),
                    ],
                  ),
                  if (log.actualAttendanceCount != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Actual Attendance: ${log.actualAttendanceCount} students',
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppTheme.inkSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await context.push('/admin/waste/${widget.mealId}');
                        ref.invalidate(mealWasteLogProvider(widget.mealId));
                      },
                      icon: const Icon(Icons.edit_note_rounded, size: 18),
                      label: const Text('View / Edit Waste Record'),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No waste record has been entered yet.',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: () async {
                      await context.push('/admin/waste/${widget.mealId}');
                      ref.invalidate(mealWasteLogProvider(widget.mealId));
                    },
                    icon: const Icon(Icons.add_task_rounded, size: 18),
                    label: const Text('Log Meal Waste'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
      loading: () => const Card(
        child: Padding(
          padding: EdgeInsets.all(16.0),
          child: LoadingView(message: 'Checking waste status...'),
        ),
      ),
      error: (e, _) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text('Unable to load waste status: ${ErrorHandler.getFriendlyErrorMessage(e)}'),
        ),
      ),
    );
  }

  Widget _buildOverallDemandList(WidgetRef ref) {
    final demandAsync = ref.watch(mealFoodDemandProvider(widget.mealId));

    return demandAsync.when(
      data: (demandItems) {
        if (demandItems.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 36.0),
              child: Column(
                children: [
                  Icon(
                    Icons.fact_check_outlined,
                    size: 48,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'No food responses yet.',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "Students haven't submitted their preferences for this meal.",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: demandItems.length,
          itemBuilder: (context, index) {
            final item = demandItems[index];
            return FoodDemandCard(demand: item);
          },
        );
      },
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 36.0),
        child: LoadingView(message: 'Loading overall demand...'),
      ),
      error: (err, _) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20.0),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: Color(0xFFDC2626),
                    size: 40,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Unable to load food demand.',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    ErrorHandler.getFriendlyErrorMessage(err),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.tonalIcon(
                    onPressed: () =>
                        ref.invalidate(mealFoodDemandProvider(widget.mealId)),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Try Again'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFilteredDemandList(WidgetRef ref, String scopeLabel) {
    final filter = CourseYearDemandFilter(
      mealId: widget.mealId,
      courseId: _selectedCourseId,
      studyYearId: _selectedStudyYearId,
    );
    final demandAsync = ref.watch(courseYearDemandProvider(filter));

    return demandAsync.when(
      data: (demandItems) {
        if (demandItems.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 36.0),
              child: Column(
                children: [
                  Icon(
                    Icons.search_off_rounded,
                    size: 48,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'No responses found',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'There are no food preferences recorded for:\n$scopeLabel',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: demandItems.length,
          itemBuilder: (context, index) {
            final item = demandItems[index];
            return CourseYearDemandCard(
              demand: item,
              showScopeBadge:
                  _selectedCourseId == null || _selectedStudyYearId == null,
            );
          },
        );
      },
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 36.0),
        child: LoadingView(message: 'Filtering demand...'),
      ),
      error: (err, _) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20.0),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: Color(0xFFDC2626),
                    size: 40,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Unable to load filtered demand.',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    ErrorHandler.getFriendlyErrorMessage(err),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.tonalIcon(
                    onPressed: () => ref.invalidate(courseYearDemandProvider(filter)),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Try Again'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPredictionList(WidgetRef ref) {
    final forecastAsync = ref.watch(mealForecastProvider(widget.mealId));

    return forecastAsync.when(
      data: (forecast) {
        final predictions = forecast.dishes;
        if (predictions.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24.0),
              child: Column(
                children: [
                  Icon(
                    Icons.soup_kitchen_outlined,
                    size: 44,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'No dishes configured for this meal yet',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF14241B),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Stage-1 ML Attendance Banner (matches FReduce slide 8!)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1F4A33),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          forecast.calendarContext.toUpperCase(),
                          style: const TextStyle(
                            color: AppTheme.amberGold,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${forecast.predictionMode.toUpperCase()} • ${(forecast.confidenceScore * 100).round()}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${forecast.totalEnrolledStudents}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 25,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              'Enrolled',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 13.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.arrow_forward_rounded,
                          color: AppTheme.amberGold),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${forecast.expectedAttendance}',
                              style: const TextStyle(
                                color: Color(0xFF9EE6A7),
                                fontSize: 29,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              'Expected (Busy-day buffer: ${forecast.expectedAttendanceP85})',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.88),
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (forecast.explanationFactors.isNotEmpty) ...[
                    const Divider(color: Colors.white24, height: 18),
                    ...forecast.explanationFactors.take(3).map(
                          (f) => Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '• $f',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.9),
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                        ),
                  ],
                ],
              ),
            ),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: predictions.length,
              itemBuilder: (context, index) {
                return FoodPredictionCard(prediction: predictions[index]);
              },
            ),
          ],
        );
      },
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 36.0),
        child: LoadingView(
            message: 'Calculating food demand forecast...'),
      ),
      error: (err, _) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20.0),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: Color(0xFFB85A3A),
                    size: 40,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Unable to calculate food recommendation.',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF14241B),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    ErrorHandler.getFriendlyErrorMessage(err),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.tonalIcon(
                    onPressed: () =>
                        ref.invalidate(mealForecastProvider(widget.mealId)),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Try Again'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
