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
  SimulateForecastResult? _simResult;

  Future<void> _retrain() async {
    setState(() => _isRetraining = true);
    try {
      await ref.read(dashboardServiceProvider).retrainMlModel();
      ref.invalidate(mlMetricsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('ML models retrained & benchmarked successfully.'),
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
    try {
      final now = DateTime.now();
      final dateStr =
          "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";
      final res = await ref.read(dashboardServiceProvider).simulateForecast(
            mealDate: dateStr,
            mealType: _simMealType,
            totalEnrolledStudents: 800,
            declaredYesStudents: _declaredYes.round(),
            declaredResponseCount: 720,
            isHoliday: _isHoliday,
            isPreHoliday: _isPreHoliday,
            isExamPeriod: _isExam,
            isSpecialMenu: _isSpecialMenu,
            safetyBlend: _safetyBlend,
          );
      setState(() => _simResult = res);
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
            tooltip: 'Retrain & Benchmark Models',
            icon: _isRetraining
                ? const SizedBox(
                    width: 18,
                    height: 18,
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
                  const LoadingView(message: 'Loading ML benchmark metrics...'),
              error: (e, _) => ErrorView(
                message: ErrorHandler.getFriendlyErrorMessage(e),
                onRetry: () => ref.invalidate(mlMetricsProvider),
              ),
            ),
            const SizedBox(height: 22),
            _buildSimulatorCard(),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricsSection(MLMetrics m) {
    final attBars = m.benchmarks.asMap().entries.map((entry) {
      final idx = entry.key;
      final row = entry.value;
      final isBase = row.modelName == 'HeuristicBaseline';
      return BarChartGroupData(
        x: idx,
        barRods: [
          BarChartRodData(
            toY: row.attendanceMae,
            color: isBase ? AppTheme.terracotta : AppTheme.sageGreen,
            width: 18,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
          ),
        ],
      );
    }).toList();

    final maxMae = m.benchmarks
        .fold<double>(10, (p, e) => e.attendanceMae > p ? e.attendanceMae : p);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
              Row(
                children: [
                  const Text(
                    'CHAMPION MODEL',
                    style: TextStyle(
                      color: AppTheme.amberGold,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      m.datasetSource.replaceAll('_', ' ').toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                m.modelType,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Trained on ${m.trainingRowsMeals} meals & ${m.trainingRowsDishes} dish logs (strict chronological 80/20 split)',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _heroKpi(
                    'Attendance MAE',
                    '${m.attendanceMae}',
                    '${m.attendanceMaeImprovementPct.toStringAsFixed(1)}% better',
                  ),
                  _heroKpi(
                    'Dish MAE',
                    '${m.dishMae}',
                    '${m.dishMaeImprovementPct.toStringAsFixed(1)}% better',
                  ),
                  _heroKpi(
                    'Dish R²',
                    m.dishR2.toStringAsFixed(3),
                    'MAPE ${m.dishMape}%',
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Attendance MAE vs. Heuristic Baseline',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: AppTheme.inkPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Lower MAE means closer-to-actual preparation and less food waste.',
                  style: TextStyle(fontSize: 12, color: AppTheme.inkSecondary),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 180,
                  child: BarChart(
                    BarChartData(
                      maxY: maxMae * 1.25,
                      barGroups: attBars,
                      borderData: FlBorderData(show: false),
                      gridData: const FlGridData(drawVerticalLine: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                        rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            getTitlesWidget: (val, _) {
                              final i = val.toInt();
                              if (i < 0 || i >= m.benchmarks.length) {
                                return const SizedBox.shrink();
                              }
                              final label = m.benchmarks[i].modelName
                                  .replaceAll('HeuristicBaseline', 'Baseline')
                                  .replaceAll('HistGradientBoosting', 'HGB')
                                  .replaceAll('RandomForest', 'RF');
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(label,
                                    style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700)),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (m.attendanceFeatureImportances.isNotEmpty) ...[
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Top Attendance Drivers (Permutation Importance)',
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppTheme.inkPrimary),
                  ),
                  const SizedBox(height: 10),
                  ...m.attendanceFeatureImportances.entries.take(6).map(
                        (e) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 4,
                                child: Text(
                                  e.key.replaceAll('_', ' '),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              Expanded(
                                flex: 5,
                                child: LinearProgressIndicator(
                                  value: e.value.clamp(0.0, 1.0),
                                  backgroundColor: AppTheme.softSage,
                                  color: AppTheme.forestGreen,
                                  minHeight: 8,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${(e.value * 100).toStringAsFixed(0)}%',
                                style: const TextStyle(
                                    fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _heroKpi(String label, String val, String sub) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.only(right: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(val,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w900)),
            Text(label,
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8), fontSize: 10)),
            Text(sub,
                style: const TextStyle(
                    color: AppTheme.amberGold,
                    fontSize: 10,
                    fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }

  Widget _buildSimulatorCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'What-If Forecast Simulator (800 Students)',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppTheme.inkPrimary,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Test how Tamil Nadu holidays, exams, special menus, and safety margin affect preparation.',
              style: TextStyle(fontSize: 12, color: AppTheme.inkSecondary),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _simMealType,
              decoration: const InputDecoration(labelText: 'Meal Type'),
              items: const [
                DropdownMenuItem(value: 'breakfast', child: Text('Breakfast')),
                DropdownMenuItem(value: 'lunch', child: Text('Lunch')),
                DropdownMenuItem(value: 'dinner', child: Text('Dinner')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _simMealType = v);
              },
            ),
            const SizedBox(height: 10),
            Text('Declared opt-ins: ${_declaredYes.round()} students'),
            Slider(
              value: _declaredYes,
              min: 150,
              max: 720,
              divisions: 57,
              activeColor: AppTheme.forestGreen,
              onChanged: (v) => setState(() => _declaredYes = v),
            ),
            Text(
                'Safety margin blend (p50 → p85): ${(_safetyBlend * 100).round()}%'),
            Slider(
              value: _safetyBlend,
              min: 0.0,
              max: 1.0,
              divisions: 20,
              activeColor: AppTheme.amberGold,
              onChanged: (v) => setState(() => _safetyBlend = v),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilterChip(
                  label: const Text('TN Holiday'),
                  selected: _isHoliday,
                  onSelected: (v) => setState(() => _isHoliday = v),
                ),
                FilterChip(
                  label: const Text('Pre-Holiday'),
                  selected: _isPreHoliday,
                  onSelected: (v) => setState(() => _isPreHoliday = v),
                ),
                FilterChip(
                  label: const Text('Exam Period'),
                  selected: _isExam,
                  onSelected: (v) => setState(() => _isExam = v),
                ),
                FilterChip(
                  label: const Text('Special Menu'),
                  selected: _isSpecialMenu,
                  onSelected: (v) => setState(() => _isSpecialMenu = v),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: _isSimulating ? null : _simulate,
              icon: _isSimulating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.auto_graph_rounded),
              label: const Text('Run ML Simulation'),
            ),
            if (_simResult != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.softSage,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Expected Attendance: ${_simResult!.expectedAttendance} (p85 upper: ${_simResult!.expectedAttendanceP85})',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                        color: AppTheme.forestGreen,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ..._simResult!.dishes.map(
                      (d) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(d.foodName,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                            Text(
                              '${d.recommendedPortions} portions (${d.recommendedKg} kg)',
                              style: const TextStyle(
                                color: AppTheme.forestGreen,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
