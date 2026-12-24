import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/meal.dart';

class MealCard extends StatelessWidget {
  final Meal meal;
  final VoidCallback onTap;
  final String actionLabel;
  final bool showDeadline;
  final Widget? trailingBadge;

  const MealCard({
    super.key,
    required this.meal,
    required this.onTap,
    this.actionLabel = 'View Food',
    this.showDeadline = true,
    this.trailingBadge,
  });

  @override
  Widget build(BuildContext context) {
    // Generate food items summary if available
    String foodSummary = meal.menuName;
    if (foodSummary.isEmpty && meal.mealItems.isNotEmpty) {
      foodSummary = meal.mealItems
          .map((item) => item.foodItem?.name ?? 'Item')
          .join(' + ');
    }

    final isClosed = meal.isDeadlinePassed;

    return Card(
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
                    color: isClosed ? Colors.grey.shade100 : AppTheme.softSage,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    meal.iconData,
                    size: 22,
                    color: isClosed
                        ? Colors.grey.shade600
                        : AppTheme.forestGreen,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    meal.displayName,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.inkPrimary,
                    ),
                  ),
                ),
                if (trailingBadge != null) ...[
                  trailingBadge!,
                  const SizedBox(width: 6),
                ],
                if (meal.mealItems.isNotEmpty)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: isClosed
                          ? Colors.grey.shade100
                          : AppTheme.softSage,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isClosed
                            ? Colors.grey.shade300
                            : AppTheme.sageGreen.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      '${meal.mealItems.length} items',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isClosed
                            ? Colors.grey.shade700
                            : AppTheme.forestGreen,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              foodSummary.isNotEmpty ? foodSummary : 'No items listed yet',
              style: const TextStyle(
                fontSize: 15,
                color: AppTheme.inkSecondary,
                height: 1.35,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (showDeadline && meal.responseDeadline != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    isClosed
                        ? Icons.lock_clock_outlined
                        : Icons.access_time_rounded,
                    size: 16,
                    color: isClosed
                        ? Colors.grey.shade600
                        : const Color(0xFFB45309),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      isClosed
                          ? 'Closed (${meal.formatDeadlineKolkata()})'
                          : 'Respond by: ${meal.formatDeadlineKolkata()}',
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
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: isClosed
                  ? OutlinedButton(
                      onPressed: onTap,
                      child: Text(actionLabel),
                    )
                  : FilledButton.tonal(
                      onPressed: onTap,
                      child: Text(actionLabel),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
