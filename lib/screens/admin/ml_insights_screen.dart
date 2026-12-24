import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/error_handler.dart';
import '../../models/ml_models.dart';
import '../../providers/api_provider.dart';
import '../../providers/dashboard_provider.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';

class MlInsightsScreen extends ConsumerStatefulWidget {
  const MlInsightsScreen({super.key});

  @override
  ConsumerState<MlInsightsScreen> createState() => _MlInsightsScreenState();
}

class _MlInsightsScreenState extends ConsumerState<MlInsightsScreen> {
  String _simMealType = 'lunch';
  double _declaredYes = 640;
  double _safetyBlend = 0.35;
  bool _isHoliday = false;
  bool _isPreHoliday = false;
  bool _isExam = false;
  bool _isSpecialMenu = false;
  bool _isRetraining = false;
  bool _isSimulating = false;
  bool _guideExpanded = false;
  SimulateForecastResult? _simResult;

  // Snapshot of inputs used for the currently displayed simulation result so
  // the plain-English summary always matches the numbers on screen.
  String _lastSimMealType = 'lunch';
  int _lastSimDeclaredYes = 640;
  double _lastSimSafetyBlend = 0.35;
  bool _lastSimIsHoliday = false;
  bool _lastSimIsPreHoliday = false;
  bool _lastSimIsExam = false;
  bool _lastSimIsSpecialMenu = false;

  Future<void> _retrain() async {
    setState(() => _isRetraining = true);
    try {
      await ref.read(dashboardServiceProvider).retrainMlModel();
      ref.invalidate(mlMetricsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('ML models retrained and compared successfully.'),
            backgroundColor: AppTheme.forestGreen,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorHandler.getFriendlyErrorMessage(e)),
            backgroundColor: AppTheme.terracotta,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isRetraining = false);
    }
  }

  Future<void> _simulate() async {
    setState(() => _isSimulating = true);
    final reqMealType = _simMealType;
    final reqDeclaredYes = _declaredYes.round();
    final reqSafetyBlend = _safetyBlend;
    final reqIsHoliday = _isHoliday;
    final reqIsPreHoliday = _isPreHoliday;
    final reqIsExam = _isExam;
    final reqIsSpecialMenu = _isSpecialMenu;

    try {
      final now = DateTime.now();
      final dateStr =
          "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";
      final res = await ref.read(dashboardServiceProvider).simulateForecast(
            mealDate: dateStr,
            mealType: reqMealType,
            totalEnrolledStudents: 800,
            declaredYesStudents: reqDeclaredYes,
            declaredResponseCount: 720,
            isHoliday: reqIsHoliday,
            isPreHoliday: reqIsPreHoliday,
            isExamPeriod: reqIsExam,
            isSpecialMenu: reqIsSpecialMenu,
            safetyBlend: reqSafetyBlend,
          );
      if (!mounted) return;
      setState(() {
        _simResult = res;
        _lastSimMealType = reqMealType;
        _lastSimDeclaredYes = reqDeclaredYes;
        _lastSimSafetyBlend = reqSafetyBlend;
        _lastSimIsHoliday = reqIsHoliday;
        _lastSimIsPreHoliday = reqIsPreHoliday;
        _lastSimIsExam = reqIsExam;
        _lastSimIsSpecialMenu = reqIsSpecialMenu;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorHandler.getFriendlyErrorMessage(e)),
            backgroundColor: AppTheme.terracotta,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSimulating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final metricsAsync = ref.watch(mlMetricsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('ML Forecasting & Simulator'),
        actions: [
          IconButton(
            tooltip: 'Retrain & Compare Models',
            icon: _isRetraining
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.model_training_rounded),
            onPressed: _isRetraining ? null : _retrain,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            metricsAsync.when(
              data: _buildMetricsSection,
              loading: () =>
                  const LoadingView(message: 'Loading ML accuracy metrics...'),
              error: (e, _) => ErrorView(
                message: ErrorHandler.getFriendlyErrorMessage(e),
                onRetry: () => ref.invalidate(mlMetricsProvider),
              ),
            ),
            const SizedBox(height: 16),
            _buildSimpleGuideCard(),
            const SizedBox(height: 18),
            _buildSimulatorCard(),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricsSection(MLMetrics m) {
    final bestAttRow = _findBestModel(
      m.benchmarks,
      (row) => row.attendanceMae,
    );
    final bestDishRow = _findBestModel(
      m.benchmarks,
      (row) => row.dishMae,
    );
    final baselineRow = _findBaseline(m.benchmarks);

    final attMaeRound = m.attendanceMae.round();
    final lowExample = math.max(0, 650 - attMaeRound);
    final highExample = 650 + attMaeRound;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Champion Model Hero Card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppTheme.forestGreen,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.workspace_premium_rounded,
                        color: AppTheme.amberGold,
                        size: 20,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'CHAMPION MODEL',
                        style: TextStyle(
                          color: AppTheme.amberGold,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.storage_rounded,
                          color: Colors.white,
                          size: 14,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          _friendlyDatasetName(m.datasetSource),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _friendlyChampionTitle(m.modelType),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _buildTrainingSubtitle(m),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.88),
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _heroKpi(
                    icon: Icons.groups_rounded,
                    label: 'Attendance MAE',
                    val: '${m.attendanceMae.toStringAsFixed(1)} students',
                    sub: m.attendanceMaeImprovementPct > 0
                        ? '${m.attendanceMaeImprovementPct.toStringAsFixed(1)}% smaller error'
                        : 'Average miss',
                  ),
                  const SizedBox(width: 10),
                  _heroKpi(
                    icon: Icons.restaurant_rounded,
                    label: 'Dish MAE',
                    val: '${m.dishMae.toStringAsFixed(1)} portions',
                    sub: m.dishMaeImprovementPct > 0
                        ? '${m.dishMaeImprovementPct.toStringAsFixed(1)}% smaller error'
                        : 'Average miss',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _heroKpi(
                    icon: Icons.show_chart_rounded,
                    label: 'Attendance Fit (R²)',
                    val: m.attendanceR2.toStringAsFixed(2),
                    sub: 'MAPE ${m.attendanceMape.toStringAsFixed(1)}% avg. off',
                  ),
                  const SizedBox(width: 10),
                  _heroKpi(
                    icon: Icons.analytics_outlined,
                    label: 'Dish Fit (R²)',
                    val: m.dishR2.toStringAsFixed(2),
                    sub: 'MAPE ${m.dishMape.toStringAsFixed(1)}% avg. off',
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.lightbulb_outline_rounded,
                      color: AppTheme.amberGold,
                      size: 19,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'In plain words: An attendance MAE of ${m.attendanceMae.toStringAsFixed(1)} means if 650 students come to eat, our forecast usually lands between $lowExample and $highExample students.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.94),
                          fontSize: 13.5,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        if (m.benchmarks.isNotEmpty) ...[
          const SizedBox(height: 16),
          _buildBenchmarkCard(
            m: m,
            bestAttRow: bestAttRow,
            bestDishRow: bestDishRow,
            baselineRow: baselineRow,
          ),
        ],

        if (m.attendanceFeatureImportances.isNotEmpty) ...[
          const SizedBox(height: 16),
          _buildDriversCard(m),
        ],
      ],
    );
  }

  Widget _heroKpi({
    required IconData icon,
    required String label,
    required String val,
    required String sub,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: AppTheme.amberGold, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              val,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              sub,
              style: const TextStyle(
                color: AppTheme.amberGold,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBenchmarkCard({
    required MLMetrics m,
    required ModelBenchmarkRow? bestAttRow,
    required ModelBenchmarkRow? bestDishRow,
    required ModelBenchmarkRow? baselineRow,
  }) {
    final maxMae = m.benchmarks.fold<double>(
      10,
      (p, e) => e.attendanceMae > p ? e.attendanceMae : p,
    );
    final chartMaxY = (maxMae * 1.25).ceilToDouble();
    final tickInterval = math.max(5.0, (chartMaxY / 4).ceilToDouble());

    final attBars = m.benchmarks.asMap().entries.map((entry) {
      final idx = entry.key;
      final row = entry.value;
      final isBase = row.modelName == 'HeuristicBaseline';
      final isBestAtt =
          bestAttRow != null && row.modelName == bestAttRow.modelName;
      return BarChartGroupData(
        x: idx,
        barRods: [
          BarChartRodData(
            toY: row.attendanceMae,
            color: isBase
                ? AppTheme.terracotta
                : (isBestAtt ? AppTheme.forestGreen : AppTheme.sageGreen),
            width: 24,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
          ),
        ],
      );
    }).toList();

    final takeaway = _buildTakeawaySummary(
      m: m,
      bestAttRow: bestAttRow,
      bestDishRow: bestDishRow,
      baselineRow: baselineRow,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.bar_chart_rounded,
                  color: AppTheme.forestGreen,
                  size: 22,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Benchmark Comparison: Old Rule vs. ML Models',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16.5,
                      color: AppTheme.inkPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Every model is tested on the same past meals it never saw during training. Lower error (MAE, RMSE, MAPE) and higher R² are better.',
              style: TextStyle(
                fontSize: 13.5,
                color: AppTheme.inkSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            // Plain-English Takeaway Banner
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.softSage,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppTheme.sageGreen.withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.trending_down_rounded,
                    color: AppTheme.forestGreen,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      takeaway,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.forestDark,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Attendance Average Miss (MAE in students)',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.inkPrimary,
              ),
            ),
            const SizedBox(height: 8),
            const Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                _LegendDot(
                  color: AppTheme.terracotta,
                  label: 'Old Rule (Baseline)',
                ),
                _LegendDot(
                  color: AppTheme.forestGreen,
                  label: 'Best ML Model',
                ),
                _LegendDot(
                  color: AppTheme.sageGreen,
                  label: 'Other ML Models',
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 200,
              child: BarChart(
                BarChartData(
                  maxY: chartMaxY,
                  barGroups: attBars,
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    horizontalInterval: tickInterval,
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 38,
                        interval: tickInterval,
                        getTitlesWidget: (val, _) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Text(
                              val.round().toString(),
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppTheme.inkSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                              textAlign: TextAlign.right,
                            ),
                          );
                        },
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 36,
                        getTitlesWidget: (val, _) {
                          final i = val.toInt();
                          if (i < 0 || i >= m.benchmarks.length) {
                            return const SizedBox.shrink();
                          }
                          final label =
                              _shortModelLabel(m.benchmarks[i].modelName);
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              label,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.inkPrimary,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Divider(color: Color(0xFFE4E0D5)),
            const SizedBox(height: 12),
            const Row(
              children: [
                Icon(
                  Icons.groups_rounded,
                  color: AppTheme.forestGreen,
                  size: 19,
                ),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Attendance Forecast Scores (students per meal)',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.inkPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...m.benchmarks.map(
              (row) => _buildBenchmarkRowCard(
                modelName: row.modelName,
                isBaseline: row.modelName == 'HeuristicBaseline',
                isChampion:
                    bestAttRow != null && row.modelName == bestAttRow.modelName,
                championLabel: 'Best Attendance',
                mae: row.attendanceMae,
                rmse: row.attendanceRmse,
                mape: row.attendanceMape,
                r2: row.attendanceR2,
              ),
            ),
            const SizedBox(height: 16),
            const Row(
              children: [
                Icon(
                  Icons.restaurant_rounded,
                  color: AppTheme.forestGreen,
                  size: 19,
                ),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Dish Portion Scores (portions per dish)',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.inkPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...m.benchmarks.map(
              (row) => _buildBenchmarkRowCard(
                modelName: row.modelName,
                isBaseline: row.modelName == 'HeuristicBaseline',
                isChampion: bestDishRow != null &&
                    row.modelName == bestDishRow.modelName,
                championLabel: 'Best Dishes',
                mae: row.dishMae,
                rmse: row.dishRmse,
                mape: row.dishMape,
                r2: row.dishR2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBenchmarkRowCard({
    required String modelName,
    required bool isBaseline,
    required bool isChampion,
    required String championLabel,
    required double mae,
    required double rmse,
    required double mape,
    required double r2,
  }) {
    final bgColor = isChampion
        ? AppTheme.softSage
        : (isBaseline ? AppTheme.terracottaSoft : const Color(0xFFFAF8F4));
    final borderColor = isChampion
        ? AppTheme.sageGreen
        : (isBaseline
            ? AppTheme.terracotta.withValues(alpha: 0.45)
            : const Color(0xFFE4E0D5));

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                _friendlyModelName(modelName),
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: isBaseline
                      ? AppTheme.terracotta
                      : AppTheme.inkPrimary,
                ),
              ),
              if (isChampion)
                _statusChip(
                  label: championLabel,
                  icon: Icons.check_circle_rounded,
                  bgColor: AppTheme.forestGreen,
                  fgColor: Colors.white,
                )
              else if (isBaseline)
                _statusChip(
                  label: 'Old Rule',
                  icon: Icons.history_rounded,
                  bgColor: AppTheme.terracotta,
                  fgColor: Colors.white,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _metricCell('MAE', mae.toStringAsFixed(1), 'avg off'),
              _metricCell('RMSE', rmse.toStringAsFixed(1), 'big misses'),
              _metricCell('MAPE', '${mape.toStringAsFixed(1)}%', '% off'),
              _metricCell('R²', r2.toStringAsFixed(2), 'fit score'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusChip({
    required String label,
    required IconData icon,
    required Color bgColor,
    required Color fgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fgColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: fgColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricCell(String label, String value, String hint) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.inkSecondary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: AppTheme.inkPrimary,
            ),
          ),
          Text(
            hint,
            style: const TextStyle(
              fontSize: 13,
              color: AppTheme.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDriversCard(MLMetrics m) {
    final entries = m.attendanceFeatureImportances.entries.take(6).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.insights_rounded,
                  color: AppTheme.forestGreen,
                  size: 22,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Top Attendance Drivers (Permutation Importance)',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.inkPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Real-world facts that move the forecast the most. Longer bars mean that clue has a bigger effect on predicted student turnout.',
              style: TextStyle(
                fontSize: 13.5,
                color: AppTheme.inkSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),
            ...entries.map((e) {
              final pct = e.value * 100;
              final pctText =
                  pct < 1 ? '${pct.toStringAsFixed(1)}%' : '${pct.round()}%';
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            _friendlyFeatureName(e.key),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.inkPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          pctText,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.forestGreen,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    LinearProgressIndicator(
                      value: e.value.clamp(0.0, 1.0),
                      backgroundColor: AppTheme.softSage,
                      color: AppTheme.forestGreen,
                      minHeight: 10,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildSimpleGuideCard() {
    return Card(
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _guideExpanded = !_guideExpanded),
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.softSage,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.menu_book_rounded,
                      color: AppTheme.forestGreen,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'How to Read These Numbers (Simple Guide)',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.inkPrimary,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Plain-English explanations with everyday hostel examples.',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AppTheme.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _guideExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: AppTheme.forestGreen,
                    size: 26,
                  ),
                ],
              ),
            ),
          ),
          if (_guideExpanded) ...[
            const Divider(height: 1, color: Color(0xFFE4E0D5)),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _guideSectionHeading('Accuracy Numbers'),
                  const _GuideItem(
                    icon: Icons.straighten_rounded,
                    title: 'MAE (Mean Absolute Error)',
                    body:
                        'Your average miss in students or portions. For example, an MAE of 14 means if 650 students actually come, we usually predict between 636 and 664.',
                  ),
                  const _GuideItem(
                    icon: Icons.warning_amber_rounded,
                    title: 'RMSE (Root Mean Squared Error)',
                    body:
                        'Like MAE, except big surprise mistake days count more heavily. A big gap between RMSE and MAE warns about occasional sudden rushes or drops.',
                  ),
                  const _GuideItem(
                    icon: Icons.percent_rounded,
                    title: 'MAPE (Mean Absolute Percentage Error)',
                    body:
                        'Average miss as a percentage of real demand. Lower is better — for example, 2.4% means we are usually within about 2 to 3 portions for every 100 needed.',
                  ),
                  const _GuideItem(
                    icon: Icons.track_changes_rounded,
                    title: 'R² (Fit / Accuracy Score)',
                    body:
                        'How closely predictions follow real ups and downs, on a scale from 0 to 1. For example, 0.96 means 96% of day-to-day changes are explained.',
                  ),
                  const SizedBox(height: 10),
                  _guideSectionHeading('Models Compared'),
                  const _GuideItem(
                    icon: Icons.history_rounded,
                    title: 'Heuristic Baseline (Old Rule)',
                    body:
                        'The old simple rule (students who said yes minus average no-shows) that all of our machine learning models are tested against.',
                  ),
                  const _GuideItem(
                    icon: Icons.show_chart_rounded,
                    title: 'Ridge',
                    body:
                        'A fast, steady straight-line formula that learns clear trends without overreacting to one unusual day.',
                  ),
                  const _GuideItem(
                    icon: Icons.account_tree_outlined,
                    title: 'Random Forest (RF)',
                    body:
                        'Builds many simple decision trees and averages their votes to handle mixed hostel patterns like weekends plus special menus.',
                  ),
                  const _GuideItem(
                    icon: Icons.layers_outlined,
                    title: 'HistGradientBoosting (HGB)',
                    body:
                        'Learns step by step, where each new tree focuses on fixing the mistakes left behind by the earlier ones.',
                  ),
                  const _GuideItem(
                    icon: Icons.workspace_premium_rounded,
                    title: 'Why the Champion Was Chosen',
                    body:
                        'We test every model on newer meals it never saw during training (the newest 20% of dates) and pick the lowest average error (MAE) separately for attendance and for dishes.',
                  ),
                  const SizedBox(height: 10),
                  _guideSectionHeading('Planning & Cooking Terms'),
                  const _GuideItem(
                    icon: Icons.shield_outlined,
                    title: 'p50 Expected vs. p85 Upper Bound & Safety Blend',
                    body:
                        'p50 is the middle, expected guess. p85 is a busy-day cushion covering about 85% of days so food does not run short. A lower blend saves more food; a higher blend keeps a bigger cushion.',
                  ),
                  const _GuideItem(
                    icon: Icons.insights_rounded,
                    title: 'Permutation Importance (Top Drivers)',
                    body:
                        'Shows which real-world facts (opt-ins, holidays, weekends, special menus) move the forecast the most, tested by shuffling one clue at a time.',
                  ),
                  const _GuideItem(
                    icon: Icons.pie_chart_outline_rounded,
                    title: 'Take-rate',
                    body:
                        'Percentage of students who actually attend a meal that take a given dish. For example, an 80% take-rate means about 8 out of 10 attendees eat it.',
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _guideSectionHeading(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.7,
          color: AppTheme.forestGreen,
        ),
      ),
    );
  }

  Widget _buildSimulatorCard() {
    final policyLabel = _safetyPolicyLabel(_safetyBlend);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Icon(
                  Icons.tune_rounded,
                  color: AppTheme.forestGreen,
                  size: 22,
                ),
                const Text(
                  'What-If Forecast Simulator',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.inkPrimary,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.softSage,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    '800-student example',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.forestGreen,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Test how holidays, exams, special menus, and your safety cushion change expected turnout and how much food to prepare.',
              style: TextStyle(
                fontSize: 13.5,
                color: AppTheme.inkSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _simMealType,
              style: const TextStyle(
                fontSize: 15,
                color: AppTheme.inkPrimary,
                fontWeight: FontWeight.w600,
              ),
              decoration: const InputDecoration(
                labelText: 'Meal Type',
                prefixIcon: Icon(Icons.restaurant_menu_rounded),
              ),
              items: const [
                DropdownMenuItem(value: 'breakfast', child: Text('Breakfast')),
                DropdownMenuItem(value: 'lunch', child: Text('Lunch')),
                DropdownMenuItem(value: 'dinner', child: Text('Dinner')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _simMealType = v);
              },
            ),
            const SizedBox(height: 16),
            Text(
              'Students who said Yes: ${_declaredYes.round()} of 800',
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.inkPrimary,
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              'How many students tapped Yes in the app before the meal.',
              style: TextStyle(fontSize: 13, color: AppTheme.inkSecondary),
            ),
            Slider(
              value: _declaredYes,
              min: 150,
              max: 720,
              divisions: 57,
              activeColor: AppTheme.forestGreen,
              onChanged: (v) => setState(() => _declaredYes = v),
            ),
            const SizedBox(height: 6),
            Text(
              'Safety margin blend (p50 to p85): ${(_safetyBlend * 100).round()}% · $policyLabel',
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.inkPrimary,
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              '0% cooks the leanest guess (saves most food). 100% keeps the full busy-day cushion.',
              style: TextStyle(fontSize: 13, color: AppTheme.inkSecondary),
            ),
            Slider(
              value: _safetyBlend,
              min: 0.0,
              max: 1.0,
              divisions: 20,
              activeColor: AppTheme.amberGold,
              onChanged: (v) => setState(() => _safetyBlend = v),
            ),
            const SizedBox(height: 6),
            const Text(
              'Day & Menu Conditions',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppTheme.inkPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _simChip(
                  label: 'TN Holiday',
                  icon: Icons.celebration_outlined,
                  selected: _isHoliday,
                  onSelected: (v) => setState(() => _isHoliday = v),
                ),
                _simChip(
                  label: 'Pre-Holiday',
                  icon: Icons.event_busy_outlined,
                  selected: _isPreHoliday,
                  onSelected: (v) => setState(() => _isPreHoliday = v),
                ),
                _simChip(
                  label: 'Exam Period',
                  icon: Icons.school_outlined,
                  selected: _isExam,
                  onSelected: (v) => setState(() => _isExam = v),
                ),
                _simChip(
                  label: 'Special Menu',
                  icon: Icons.star_outline_rounded,
                  selected: _isSpecialMenu,
                  onSelected: (v) => setState(() => _isSpecialMenu = v),
                ),
              ],
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: _isSimulating ? null : _simulate,
              icon: _isSimulating
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.auto_graph_rounded),
              label: Text(
                _isSimulating ? 'Running Simulation...' : 'Run ML Simulation',
              ),
            ),
            if (_simResult != null) ...[
              const SizedBox(height: 18),
              _buildSimulationResults(_simResult!),
            ],
          ],
        ),
      ),
    );
  }

  Widget _simChip({
    required String label,
    required IconData icon,
    required bool selected,
    required ValueChanged<bool> onSelected,
  }) {
    return FilterChip(
      avatar: Icon(
        icon,
        size: 17,
        color: selected ? Colors.white : AppTheme.forestGreen,
      ),
      label: Text(label),
      selected: selected,
      selectedColor: AppTheme.forestGreen,
      checkmarkColor: Colors.white,
      labelStyle: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        color: selected ? Colors.white : AppTheme.forestGreen,
      ),
      onSelected: onSelected,
    );
  }

  Widget _buildSimulationResults(SimulateForecastResult res) {
    final bufferGap =
        math.max(0, res.expectedAttendanceP85 - res.expectedAttendance);
    final summarySentence = _buildSimSummarySentence(res);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.softSage,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.sageGreen.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Plain-English Summary Sentence
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFD5E2D7)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.summarize_outlined,
                  color: AppTheme.forestGreen,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    summarySentence,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.inkPrimary,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Attendance Stat Boxes
          Row(
            children: [
              Expanded(
                child: _simStatBox(
                  icon: Icons.groups_rounded,
                  title: 'Expected (p50)',
                  value: '${res.expectedAttendance} students',
                  meaning: 'Typical middle turnout forecast',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _simStatBox(
                  icon: Icons.shield_outlined,
                  title: 'Busy-Day Buffer (p85)',
                  value: '${res.expectedAttendanceP85} students',
                  meaning: 'Covers ~85% of days (+$bufferGap extra)',
                ),
              ),
            ],
          ),
          if (res.explanationFactors.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Row(
              children: [
                Icon(
                  Icons.fact_check_outlined,
                  color: AppTheme.forestGreen,
                  size: 19,
                ),
                SizedBox(width: 6),
                Text(
                  'Why the model predicted this',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.forestDark,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...res.explanationFactors.map(
              (factor) => Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.check_circle_outline_rounded,
                        size: 16,
                        color: AppTheme.forestGreen,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        factor,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppTheme.inkPrimary,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (res.dishes.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Row(
              children: [
                Icon(
                  Icons.soup_kitchen_rounded,
                  color: AppTheme.forestGreen,
                  size: 19,
                ),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Recommended Dish Quantities',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.forestDark,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            const Text(
              'Take-rate shows what % of students who attend usually eat each dish.',
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.inkSecondary,
              ),
            ),
            const SizedBox(height: 8),
            ...res.dishes.map(_buildSimDishTile),
          ],
        ],
      ),
    );
  }

  Widget _simStatBox({
    required IconData icon,
    required String title,
    required String value,
    required String meaning,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD5E2D7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppTheme.forestGreen),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.inkSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppTheme.forestDark,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            meaning,
            style: const TextStyle(
              fontSize: 13,
              color: AppTheme.inkSecondary,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSimDishTile(SimulateDishResult d) {
    final outOfTen = (d.takeRatePct / 10).round().clamp(0, 10);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD5E2D7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  d.foodName,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.inkPrimary,
                  ),
                ),
              ),
              if (d.portionGrams > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.warmCream,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE4E0D5)),
                  ),
                  child: Text(
                    '${d.portionGrams} g / portion',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.inkSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Cook ${d.recommendedPortions} portions (${d.recommendedKg.toStringAsFixed(1)} kg)',
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.forestGreen,
                ),
              ),
              Text(
                'Expected: ${d.expectedPortions.toStringAsFixed(0)}',
                style: const TextStyle(
                  fontSize: 13.5,
                  color: AppTheme.inkSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.pie_chart_outline_rounded,
                  size: 15,
                  color: AppTheme.inkSecondary,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Historical take-rate: ${d.takeRatePct.toStringAsFixed(1)}% (about $outOfTen in 10 attendees usually take this dish).',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.inkSecondary,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _buildSimSummarySentence(SimulateForecastResult res) {
    final activeChanges = <String>[];
    if (_lastSimIsHoliday) {
      activeChanges.add('a Tamil Nadu holiday (fewer students stay back)');
    }
    if (_lastSimIsPreHoliday) {
      activeChanges.add('the day before a holiday (many leave early)');
    }
    if (_lastSimIsExam) {
      activeChanges.add('an exam period (more students eat in the mess)');
    }
    if (_lastSimIsSpecialMenu) {
      activeChanges.add('a special menu (draws extra turnout)');
    }

    final conditionText = activeChanges.isEmpty
        ? 'a regular day with no holiday, exam, or special-menu toggle active'
        : activeChanges.join(', ');

    final blendPct = (_lastSimSafetyBlend * 100).round();
    final policyText = _lastSimSafetyBlend <= 0.20
        ? 'a lean $blendPct% safety blend that prioritizes cutting food waste'
        : (_lastSimSafetyBlend >= 0.65
            ? 'a cautious $blendPct% safety blend that protects against running short'
            : 'a balanced $blendPct% safety blend between saving food and keeping a cushion');

    return 'For $_lastSimMealType with $_lastSimDeclaredYes students saying Yes on $conditionText, the model expects about ${res.expectedAttendance} attendees (up to ${res.expectedAttendanceP85} on a busy day) and uses $policyText.';
  }

  String _buildTakeawaySummary({
    required MLMetrics m,
    required ModelBenchmarkRow? bestAttRow,
    required ModelBenchmarkRow? bestDishRow,
    required ModelBenchmarkRow? baselineRow,
  }) {
    final bestAttName = bestAttRow != null
        ? _friendlyModelName(bestAttRow.modelName)
        : 'our best ML model';
    final baseAttMae = m.baselineAttendanceMae > 0
        ? m.baselineAttendanceMae
        : (baselineRow?.attendanceMae ?? 0.0);
    final baseDishMae = m.baselineDishMae > 0
        ? m.baselineDishMae
        : (baselineRow?.dishMae ?? 0.0);

    final parts = <String>[];
    if (m.attendanceMaeImprovementPct > 0 && baseAttMae > 0) {
      parts.add(
        'Our best ML model ($bestAttName) reduces attendance errors by ${m.attendanceMaeImprovementPct.toStringAsFixed(1)}% compared to the old estimate (from ~${baseAttMae.toStringAsFixed(1)} down to ~${m.attendanceMae.toStringAsFixed(1)} students off).',
      );
    } else {
      parts.add(
        'Current champion model ($bestAttName) averages ~${m.attendanceMae.toStringAsFixed(1)} students off per meal.',
      );
    }

    if (m.dishMaeImprovementPct > 0 && baseDishMae > 0) {
      final bestDishName = bestDishRow != null
          ? _friendlyModelName(bestDishRow.modelName)
          : 'our best dish model';
      parts.add(
        'For individual dishes, $bestDishName cuts errors by ${m.dishMaeImprovementPct.toStringAsFixed(1)}% (from ~${baseDishMae.toStringAsFixed(1)} down to ~${m.dishMae.toStringAsFixed(1)} portions off).',
      );
    }
    return parts.join(' ');
  }

  String _buildTrainingSubtitle(MLMetrics m) {
    final holdout = m.holdoutRowsMeals > 0
        ? ' Tested on the newest ${m.holdoutRowsMeals} meals it had never seen before.'
        : ' Tested on the newest 20% of meals it had never seen before.';
    return 'Trained on ${m.trainingRowsMeals} past meals and ${m.trainingRowsDishes} dish logs.$holdout';
  }

  ModelBenchmarkRow? _findBaseline(List<ModelBenchmarkRow> rows) {
    for (final r in rows) {
      if (r.modelName == 'HeuristicBaseline') return r;
    }
    return null;
  }

  ModelBenchmarkRow? _findBestModel(
    List<ModelBenchmarkRow> rows,
    double Function(ModelBenchmarkRow) metric,
  ) {
    final candidates =
        rows.where((r) => r.modelName != 'HeuristicBaseline').toList();
    if (candidates.isEmpty) return rows.isEmpty ? null : rows.first;
    candidates.sort((a, b) => metric(a).compareTo(metric(b)));
    return candidates.first;
  }

  String _friendlyDatasetName(String raw) {
    if (raw == 'synthetic_tamil_nadu') return 'TN Hostel Dataset';
    if (raw.trim().isEmpty) return 'Hostel Data';
    return raw
        .split('_')
        .where((s) => s.isNotEmpty)
        .map((s) => '${s[0].toUpperCase()}${s.substring(1)}')
        .join(' ');
  }

  String _friendlyChampionTitle(String raw) {
    if (raw.contains('Att:') && raw.contains('Dish:')) {
      final parts = raw.split('+').map((e) => e.trim()).toList();
      final formatted = <String>[];
      for (final p in parts) {
        if (p.startsWith('Att:')) {
          formatted
              .add('Attendance: ${_friendlyModelName(p.substring(4).trim())}');
        } else if (p.startsWith('Dish:')) {
          formatted
              .add('Dishes: ${_friendlyModelName(p.substring(5).trim())}');
        } else if (p == 'QuantileP85') {
          formatted.add('Safety Buffer: p85 Busy-Day Cushion');
        } else {
          formatted.add(p);
        }
      }
      return formatted.join('\n');
    }
    return raw.isEmpty ? 'Forecasting Champion' : raw;
  }

  String _friendlyModelName(String raw) {
    switch (raw) {
      case 'HeuristicBaseline':
        return 'Heuristic Baseline (Old Rule)';
      case 'HistGradientBoosting':
        return 'HistGradientBoosting (HGB)';
      case 'RandomForest':
        return 'Random Forest (RF)';
      case 'Ridge':
        return 'Ridge Regression';
      default:
        return raw;
    }
  }

  String _shortModelLabel(String raw) {
    switch (raw) {
      case 'HeuristicBaseline':
        return 'Old Rule';
      case 'HistGradientBoosting':
        return 'HGB';
      case 'RandomForest':
        return 'RF';
      case 'Ridge':
        return 'Ridge';
      default:
        return raw;
    }
  }

  String _friendlyFeatureName(String key) {
    const labels = <String, String>{
      'declared_yes_students': 'Students who said Yes',
      'declared_yes_ratio': 'Share of hostel opting in',
      'declared_response_count': 'Total students who replied',
      'is_pre_holiday': 'Day before a holiday',
      'is_post_holiday': 'Day after a holiday',
      'is_holiday': 'Holiday or semester break',
      'is_special_menu': 'Special menu day',
      'is_special_day': 'Special college event day',
      'is_exam_period': 'Exam period',
      'is_weekend': 'Weekend',
      'is_monsoon_season': 'Monsoon / rainy season',
      'dow': 'Day of the week',
      'dow_sin': 'Weekly cycle pattern',
      'dow_cos': 'Weekly cycle pattern',
      'rolling_28_meal_dow_att_rate': 'Recent same-day average',
      'rolling_7_meal_att_rate': 'Last 7 days average',
      'rolling_14_no_show_rate': 'Recent no-show rate',
      'meal_type_code': 'Meal type (Breakfast / Lunch / Dinner)',
    };
    final mapped = labels[key];
    if (mapped != null) return mapped;
    final clean = key.replaceAll('_', ' ').trim();
    if (clean.isEmpty) return key;
    return '${clean[0].toUpperCase()}${clean.substring(1)}';
  }

  String _safetyPolicyLabel(double blend) {
    if (blend <= 0.20) return 'Lean / Food-Saving';
    if (blend >= 0.65) return 'Extra Safe Cushion';
    return 'Balanced';
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 11,
          height: 11,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppTheme.inkSecondary,
          ),
        ),
      ],
    );
  }
}

class _GuideItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;

  const _GuideItem({
    required this.icon,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppTheme.softSage,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 17, color: AppTheme.forestGreen),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.inkPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppTheme.inkSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
