import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/error_handler.dart';
import '../../models/student_history.dart';
import '../../providers/profile_provider.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';

class StudentHistoryScreen extends ConsumerWidget {
  const StudentHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(studentMealHistoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('My Meal History')),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(studentMealHistoryProvider),
        child: historyAsync.when(
          data: (history) {
            return SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppTheme.forestGreen,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'YOUR ACCURACY SCORE',
                          style: TextStyle(
                            color: AppTheme.amberGold,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${history.preferenceAccuracyPct.toStringAsFixed(1)}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 36,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'How often your meal choices matched your ID card scans',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.88),
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            _miniStat('Attended', '${history.attendedCount}'),
                            _miniStat('No-Shows', '${history.noShowCount}'),
                            _miniStat('Walk-ins', '${history.walkInCount}'),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Recent Meals',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (history.entries.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: Text('No meal history yet.')),
                      ),
                    )
                  else
                    ...history.entries.map(_buildEntryCard),
                ],
              ),
            );
          },
          loading: () => const LoadingView(message: 'Loading meal history...'),
          error: (e, _) => ErrorView(
            message: ErrorHandler.getFriendlyErrorMessage(e),
            onRetry: () => ref.invalidate(studentMealHistoryProvider),
          ),
        ),
      ),
    );
  }

  Widget _miniStat(String label, String val) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              val,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEntryCard(StudentMealHistoryEntry entry) {
    Color badgeBg;
    Color badgeFg;
    String badgeText;
    switch (entry.outcome) {
      case 'kept_promise':
        badgeBg = AppTheme.softSage;
        badgeFg = AppTheme.forestGreen;
        badgeText = 'Verified';
      case 'no_show':
        badgeBg = AppTheme.terracottaSoft;
        badgeFg = AppTheme.terracotta;
        badgeText = 'No-Show';
      case 'walk_in':
        badgeBg = AppTheme.amberSoft;
        badgeFg = const Color(0xFF92400E);
        badgeText = 'Walk-in';
      case 'pending':
        badgeBg = Colors.grey.shade100;
        badgeFg = Colors.grey.shade700;
        badgeText = 'Pending';
      default:
        badgeBg = Colors.grey.shade100;
        badgeFg = Colors.grey.shade700;
        badgeText = 'Skipped';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '${entry.mealType.toUpperCase()} • ${entry.mealDate}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.inkSecondary,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: badgeFg,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              entry.menuName,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppTheme.inkPrimary,
              ),
            ),
            if (entry.declaredItems.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Chosen items: ${entry.declaredItems.join(", ")}',
                style: const TextStyle(fontSize: 13.5, color: AppTheme.forestGreen),
              ),
            ],
            if (entry.attendedVerified) ...[
              const SizedBox(height: 5),
              const Row(
                children: [
                  Icon(Icons.qr_code_scanner_rounded,
                      size: 16, color: AppTheme.sageGreen),
                  SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      'ID card scanned at mess counter',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.sageGreen,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
