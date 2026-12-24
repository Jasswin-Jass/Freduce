import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/error_handler.dart';
import '../../models/sustainability_models.dart';
import '../../models/waste_statistic.dart';
import '../../providers/dashboard_provider.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';

class WasteStatsScreen extends ConsumerWidget {
  const WasteStatsScreen({super.key});

  static const List<String> _weekdays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _formatDateShort(DateTime d) {
    return '${d.day} ${_months[d.month - 1]}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(wasteStatisticsProvider(7));
    final impactAsync = ref.watch(sustainabilityImpactProvider(30));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Food Waste Statistics'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh Statistics',
            onPressed: () {
              ref.invalidate(wasteStatisticsProvider(7));
              ref.invalidate(sustainabilityImpactProvider(30));
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(wasteStatisticsProvider(7));
          ref.invalidate(sustainabilityImpactProvider(30));
        },
        child: statsAsync.when(
          data: (stats) {
            if (stats.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32.0,
                    vertical: 60.0,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.bar_chart_rounded,
                        size: 64,
                        color: Colors.grey.shade400,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'No waste records available yet.',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Statistics will appear after the canteen records completed meals.',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey.shade600,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              );
            }

            // 1. Calculate Aggregate Metrics
            final now = DateTime.now();
            final todayStat = stats.where((s) => _isSameDay(s.mealDate, now)).firstOrNull;

            double totalPrepared = 0.0;
            double totalServed = 0.0;
            double totalWasted = 0.0;
            int totalMealsLogged = 0;

            for (var s in stats) {
              totalPrepared += s.preparedPortions;
              totalServed += s.servedPortions;
              totalWasted += s.wastedPortions;
              totalMealsLogged += s.mealsLogged;
            }

            final weightedWastePercent = totalPrepared > 0
                ? (totalWasted / totalPrepared) * 100
                : 0.0;

            return SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Subheader
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Last 7 Days',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '$totalMealsLogged meals logged',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Top Summary Cards Grid
                  Row(
                    children: [
                      // Today's Waste
                      Expanded(
                        child: Card(
                          color: Colors.white,
                          child: Padding(
                            padding: const EdgeInsets.all(14.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(
                                      Icons.today_rounded,
                                      size: 16,
                                      color: Color(0xFF15803D),
                                    ),
                                    SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        "Today's Waste",
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF475569),
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  todayStat != null
                                      ? '${todayStat.wastedPortions.toInt()} portions'
                                      : 'No data',
                                  style: TextStyle(
                                    fontSize: todayStat != null ? 19 : 16,
                                    fontWeight: FontWeight.bold,
                                    color: todayStat != null
                                        ? const Color(0xFF0F172A)
                                        : Colors.grey.shade500,
                                  ),
                                ),
                                if (todayStat != null) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    '${todayStat.wastePercentage.toStringAsFixed(1)}% waste',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: Colors.amber.shade900,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),

                      // 7-Day Total Waste
                      Expanded(
                        child: Card(
                          color: Colors.white,
                          child: Padding(
                            padding: const EdgeInsets.all(14.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(
                                      Icons.date_range_rounded,
                                      size: 16,
                                      color: Color(0xFF2563EB),
                                    ),
                                    SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        '7-Day Total',
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF475569),
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  '${totalWasted.toInt()} portions',
                                  style: const TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${weightedWastePercent.toStringAsFixed(1)}% overall',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.blue.shade800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // 7-Day Bar Chart Card
                  Card(
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Waste by Day (Wasted Portions)',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Only days with recorded meals are included.',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: Colors.grey.shade700,
                            ),
                          ),
                          const SizedBox(height: 24),
                          SizedBox(
                            height: 220,
                            child: _buildBarChart(stats),
                          ),
                          const SizedBox(height: 12),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // 7-Day Summary Operational Breakdown Card
                  Card(
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '7-Day Meal Totals',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _buildSummaryRow(
                            'Prepared',
                            '${totalPrepared.toInt()} portions',
                            const Color(0xFF2563EB),
                          ),
                          const Divider(height: 16),
                          _buildSummaryRow(
                            'Served',
                            '${totalServed.toInt()} portions',
                            const Color(0xFF15803D),
                          ),
                          const Divider(height: 16),
                          _buildSummaryRow(
                            'Wasted',
                            '${totalWasted.toInt()} portions',
                            const Color(0xFFDC2626),
                          ),
                          const Divider(height: 16),
                          _buildSummaryRow(
                            'Average Waste %',
                            '${weightedWastePercent.toStringAsFixed(1)}%',
                            const Color(0xFF0F172A),
                            isBold: true,
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // SDG 12.3/12.5 Sustainability Impact & Dish-Level Breakdown
                  impactAsync.when(
                    data: _buildSustainabilitySection,
                    loading: () => const SizedBox.shrink(),
                    error: (_, __) => const SizedBox.shrink(),
                  ),

                  const SizedBox(height: 24),
                ],
              ),
            );
          },
          loading: () => const LoadingView(
            message: 'Loading 7-day waste statistics...',
          ),
          error: (err, _) => ErrorView(
            message: ErrorHandler.getFriendlyErrorMessage(err),
            onRetry: () => ref.invalidate(wasteStatisticsProvider(7)),
          ),
        ),
      ),
    );
  }

  Widget _buildSustainabilitySection(SustainabilityImpact impact) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppTheme.amberGold,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'SDG 12 • 30-DAY SUSTAINABILITY IMPACT',
                style: TextStyle(
                  color: AppTheme.inkPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.7,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${impact.totalWastedKg.toStringAsFixed(1)} kg wasted (${impact.overallWastePct.toStringAsFixed(1)}% of ${impact.totalPreparedKg.toStringAsFixed(1)} kg)',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '₹${impact.estimatedCostWastedInr.toStringAsFixed(0)}\nCost lost',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '${(impact.estimatedWaterWastedLiters / 1000).toStringAsFixed(1)} kL\nWater used',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '${impact.estimatedCo2WastedKg.toStringAsFixed(1)} kg\nCO₂e impact',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
              if (impact.avgAttendanceMae != null || impact.avgDishMae != null) ...[
                const Divider(color: Colors.white38, height: 18),
                Text(
                  'Avg forecast miss — Attendance: ${impact.avgAttendanceMae ?? "N/A"} students | Dishes: ${impact.avgDishMae ?? "N/A"} portions',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (impact.dishBreakdown.isNotEmpty) ...[
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Waste by Dish (Top Leftovers)',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ...impact.dishBreakdown.take(8).map(
                        (d) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 4,
                                child: Text(
                                  d.foodName,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700, fontSize: 14),
                                ),
                              ),
                              Expanded(
                                flex: 3,
                                child: Text(
                                  '${d.wastedKg.toStringAsFixed(1)} kg / ${d.preparedKg.toStringAsFixed(1)} kg',
                                  style: const TextStyle(
                                      fontSize: 13, color: AppTheme.inkSecondary),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 4),
                                decoration: BoxDecoration(
                                  color: d.wastePercentage >= 15
                                      ? AppTheme.terracottaSoft
                                      : AppTheme.softSage,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${d.wastePercentage.toStringAsFixed(1)}%',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: d.wastePercentage >= 15
                                        ? AppTheme.terracotta
                                        : AppTheme.forestGreen,
                                  ),
                                ),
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

  Widget _buildSummaryRow(
    String label,
    String value,
    Color valueColor, {
    bool isBold = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
            color: const Color(0xFF334155),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  Widget _buildBarChart(List<WasteStatistic> stats) {
    // Determine maximum waste portion for Y-axis scaling
    double maxWaste = 10.0;
    for (var s in stats) {
      if (s.wastedPortions > maxWaste) {
        maxWaste = s.wastedPortions;
      }
    }
    final maxY = (maxWaste * 1.2).ceilToDouble();

    // Map each stat to a BarChartGroupData
    final groups = <BarChartGroupData>[];
    for (int i = 0; i < stats.length; i++) {
      final stat = stats[i];
      groups.add(
        BarChartGroupData(
          x: i,
          barRods: [
            BarChartRodData(
              toY: stat.wastedPortions,
              color: stat.wastedPortions > 0
                  ? const Color(0xFFEF4444)
                  : const Color(0xFF22C55E),
              width: 18,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(6),
              ),
            ),
          ],
        ),
      );
    }

    return BarChart(
      BarChartData(
        alignment: BarChartAlignment.spaceAround,
        maxY: maxY,
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              if (groupIndex < 0 || groupIndex >= stats.length) return null;
              final stat = stats[groupIndex];
              return BarTooltipItem(
                '${_formatDateShort(stat.mealDate)}\n',
                const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13.5,
                ),
                children: [
                  TextSpan(
                    text: 'Wasted: ${stat.wastedPortions.toInt()} portions\n',
                    style: const TextStyle(
                      color: Color(0xFFFCA5A5),
                      fontSize: 12.5,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                  TextSpan(
                    text: '(${stat.wastePercentage.toStringAsFixed(1)}% waste)',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        titlesData: FlTitlesData(
          show: true,
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              getTitlesWidget: (double value, TitleMeta meta) {
                final index = value.toInt();
                if (index < 0 || index >= stats.length) {
                  return const SizedBox.shrink();
                }
                final stat = stats[index];
                final dayOfWeek = _weekdays[stat.mealDate.weekday - 1];
                final dateText = '${stat.mealDate.day}';

                return Padding(
                  padding: const EdgeInsets.only(top: 6.0),
                  child: Text(
                    '$dayOfWeek\n$dateText',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF64748B),
                    ),
                  ),
                );
              },
            ),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 38,
              getTitlesWidget: (double value, TitleMeta meta) {
                if (value % (maxY > 20 ? 10 : 5) != 0 && value != 0) {
                  return const SizedBox.shrink();
                }
                return Text(
                  value.toInt().toString(),
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF64748B),
                  ),
                );
              },
            ),
          ),
        ),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: maxY > 20 ? 10 : 5,
          getDrawingHorizontalLine: (value) => FlLine(
            color: Colors.grey.shade200,
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        barGroups: groups,
      ),
    );
  }
}
