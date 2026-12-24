import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/theme/app_theme.dart';
import '../models/meal.dart';

class AdminMealMenuCard extends StatelessWidget {
  final Meal meal;

  const AdminMealMenuCard({
    super.key,
    required this.meal,
  });

  @override
  Widget build(BuildContext context) {
    final nowKolkata =
        DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    final todayStr =
        "${nowKolkata.year.toString().padLeft(4, '0')}-${nowKolkata.month.toString().padLeft(2, '0')}-${nowKolkata.day.toString().padLeft(2, '0')}";
    final isPast = meal.mealDate.compareTo(todayStr) < 0;
    final isClosed = meal.isDeadlinePassed;

    Widget statusBadge;
    if (isPast) {
      statusBadge = Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Text(
          'Completed',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: Colors.grey.shade700,
          ),
        ),
      );
    } else if (isClosed) {
      statusBadge = Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: AppTheme.amberSoft,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.amberGold.withValues(alpha: 0.6)),
        ),
        child: const Text(
          'Closed',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: Color(0xFF92400E),
          ),
        ),
      );
    } else {
      statusBadge = Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: AppTheme.softSage,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.sageGreen.withValues(alpha: 0.5)),
        ),
        child: const Text(
          'Open',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: AppTheme.forestGreen,
          ),
        ),
      );
    }

    String foodSummary = meal.menuName;
    if (foodSummary.isEmpty && meal.mealItems.isNotEmpty) {
      foodSummary = meal.mealItems
          .map((item) => item.foodItem?.name ?? 'Item')
          .join(' + ');
    }

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isPast ? Colors.grey.shade100 : AppTheme.softSage,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    meal.iconData,
                    size: 22,
                    color: isPast
                        ? Colors.grey.shade600
                        : AppTheme.forestGreen,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    meal.displayName,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.inkPrimary,
                    ),
                  ),
                ),
                statusBadge,
              ],
            ),
            const SizedBox(height: 10),
            Text(
              foodSummary.isNotEmpty ? foodSummary : 'No food items added',
              style: const TextStyle(
                fontSize: 15,
                color: AppTheme.inkPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (meal.mealItems.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: meal.mealItems.map((item) {
                  final name = item.foodItem?.name ?? 'Item';
                  return Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.warmCream,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '$name (${item.portionGrams}g)',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.inkSecondary,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
            if (meal.responseDeadline != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    Icons.timer_outlined,
                    size: 16,
                    color: isClosed
                        ? Colors.grey.shade600
                        : const Color(0xFF92400E),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Deadline: ${meal.formatDeadlineKolkata()}',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: isClosed
                            ? Colors.grey.shade600
                            : const Color(0xFF92400E),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      context.push('/admin/menu/${meal.id}/edit');
                    },
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: Text(isPast ? 'View Menu' : 'Edit Menu'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () {
                      context.push('/admin/meal/${meal.id}');
                    },
                    icon: const Icon(Icons.analytics_outlined, size: 18),
                    label: const Text('View Demand'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
