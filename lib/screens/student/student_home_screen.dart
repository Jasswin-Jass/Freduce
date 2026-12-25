import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/error_handler.dart';
import '../../models/actionable_meal_group.dart';
import '../../models/meal.dart';
import '../../providers/auth_provider.dart';
import '../../providers/meal_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/response_provider.dart';
import '../../widgets/error_view.dart';
import '../../widgets/freduce_logo.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/meal_card.dart';

class StudentHomeScreen extends ConsumerWidget {
  const StudentHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(currentProfileProvider);
    final groupsAsync = ref.watch(actionableMealGroupsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FReduceLogo(size: 28),
            SizedBox(width: 10),
            Flexible(
              child: Text(
                'FReduce',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.badge_outlined),
            tooltip: 'My ID Barcode',
            onPressed: () => context.push('/student/id-card'),
          ),
          IconButton(
            icon: const Icon(Icons.history_rounded),
            tooltip: 'Meal History',
            onPressed: () => context.push('/student/history'),
          ),
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            tooltip: 'Logout',
            onPressed: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Log Out'),
                  content: const Text('Are you sure you want to log out?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Logout'),
                    ),
                  ],
                ),
              );

              if (confirm == true) {
                await ref.read(authNotifierProvider.notifier).signOut();
              }
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(currentProfileProvider);
          ref.invalidate(actionableMealGroupsProvider);
          ref.invalidate(upcomingMealsProvider);
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Student Header Profile Card
              profileAsync.when(
                data: (profile) {
                  final name = profile?.fullName.isNotEmpty == true
                      ? profile!.fullName
                      : 'Student';
                  final rollNo = profile?.rollNumber ?? 'Roll No N/A';
                  final courseName =
                      profile?.course?.name ?? profile?.course?.code ?? 'Course';
                  final yearLabel =
                      profile?.studyYear?.label ?? 'Year';
                  final hostelName = profile?.hostelName?.trim() ?? '';
                  final collegeName = profile?.collegeName?.trim() ?? '';
                  final hostelLine = [hostelName, collegeName]
                      .where((s) => s.isNotEmpty)
                      .join(' • ');

                  return Card(
                    color: AppTheme.forestGreen,
                    child: Padding(
                      padding: const EdgeInsets.all(20.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.person_rounded,
                                  color: Colors.white,
                                  size: 24,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Welcome, $name',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            rollNo,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.95),
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$courseName • $yearLabel',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 14.5,
                            ),
                          ),
                          if (hostelLine.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.apartment_rounded,
                                    color: AppTheme.amberGold,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      hostelLine,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    side: const BorderSide(color: Colors.white54),
                                    minimumSize: const Size(0, 44),
                                  ),
                                  onPressed: () => context.push('/student/id-card'),
                                  icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                                  label: const Text('ID Barcode'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    side: const BorderSide(color: Colors.white54),
                                    minimumSize: const Size(0, 44),
                                  ),
                                  onPressed: () => context.push('/student/history'),
                                  icon: const Icon(Icons.history_rounded, size: 18),
                                  label: const Text('Meal History'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
                loading: () => const Card(
                  child: Padding(
                    padding: EdgeInsets.all(24.0),
                    child: LoadingView(message: 'Loading profile...'),
                  ),
                ),
                error: (err, _) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Text('Error loading profile: ${ErrorHandler.getFriendlyErrorMessage(err)}'),
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // Advance Meal Planning Section
              groupsAsync.when(
                data: (groups) {
                  if (groups.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 40.0),
                        child: Column(
                          children: [
                            Icon(
                              Icons.calendar_today_outlined,
                              size: 48,
                              color: Colors.grey.shade400,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No upcoming meals scheduled',
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  // Find the next actionable group, or fallback to first group
                  ActionableMealGroup targetGroup;
                  try {
                    targetGroup = groups.firstWhere((g) => g.isNextActionable);
                  } catch (_) {
                    targetGroup = groups.first;
                  }

                  final otherGroups =
                      groups.where((g) => g.mealDate != targetGroup.mealDate).toList();

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Active Meal Day Section Header
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  targetGroup.formatDisplayDate(),
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  targetGroup.isActionable
                                      ? 'Open for your meal choices'
                                      : 'Responses closed',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: targetGroup.isActionable
                                        ? AppTheme.forestGreen
                                        : Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 11, vertical: 6),
                            decoration: BoxDecoration(
                              color: targetGroup.isActionable
                                  ? AppTheme.softSage
                                  : Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: targetGroup.isActionable
                                    ? AppTheme.sageGreen.withValues(alpha: 0.4)
                                    : Colors.grey.shade300,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  targetGroup.isActionable
                                      ? Icons.edit_calendar_rounded
                                      : Icons.lock_clock_outlined,
                                  size: 16,
                                  color: targetGroup.isActionable
                                      ? AppTheme.forestGreen
                                      : Colors.grey.shade700,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  targetGroup.isActionable ? 'Open' : 'Closed',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: targetGroup.isActionable
                                        ? AppTheme.forestGreen
                                        : Colors.grey.shade700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      if (targetGroup.earliestDeadline != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: AppTheme.amberSoft,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppTheme.amberGold.withValues(alpha: 0.5)),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.timer_outlined,
                                size: 18,
                                color: Color(0xFF92400E),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Respond by: ${targetGroup.formatEarliestDeadline()}',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF92400E),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 12),

                      // Meals for Target Actionable Day
                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: targetGroup.meals.length,
                        itemBuilder: (context, index) {
                          final meal = targetGroup.meals[index];
                          return _StudentMealItemCard(meal: meal);
                        },
                      ),

                      // Other Upcoming Meal Dates
                      if (otherGroups.isNotEmpty) ...[
                        const SizedBox(height: 28),
                        const Text(
                          'Later Upcoming Menus',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.inkPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Preview upcoming meals. You can pick your dishes once earlier deadlines close.',
                          style: TextStyle(
                            fontSize: 14,
                            color: AppTheme.inkSecondary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ...otherGroups.map((group) {
                          return _UpcomingDateExpansionCard(group: group);
                        }),
                      ],
                    ],
                  );
                },
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40.0),
                  child: LoadingView(message: 'Loading advance meal schedule...'),
                ),
                error: (err, _) => ErrorView(
                  message: ErrorHandler.getFriendlyErrorMessage(err),
                  onRetry: () => ref.invalidate(actionableMealGroupsProvider),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StudentMealItemCard extends ConsumerWidget {
  final Meal meal;

  const _StudentMealItemCard({required this.meal});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final responsesAsync = ref.watch(userMealResponsesProvider(meal.id));
    final isClosed = meal.isDeadlinePassed;

    return responsesAsync.when(
      data: (responses) {
        final hasResponded = responses.isNotEmpty;

        Widget? badge;
        if (hasResponded) {
          badge = Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: AppTheme.softSage,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppTheme.sageGreen.withValues(alpha: 0.5)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.check_circle_rounded,
                    size: 14, color: AppTheme.forestGreen),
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
          );
        } else if (isClosed) {
          badge = Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: Text(
              'Closed',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade700,
              ),
            ),
          );
        } else {
          badge = Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: AppTheme.amberSoft,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppTheme.amberGold.withValues(alpha: 0.6)),
            ),
            child: const Text(
              'Pending',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: Color(0xFF92400E),
              ),
            ),
          );
        }

        final actionLabel = isClosed
            ? 'View Choices'
            : (hasResponded ? 'Edit Preferences' : 'Select Preferences');

        return MealCard(
          meal: meal,
          actionLabel: actionLabel,
          trailingBadge: badge,
          onTap: () {
            context.push('/student/meal/${meal.id}');
          },
        );
      },
      loading: () => MealCard(
        meal: meal,
        actionLabel: isClosed ? 'View Choices' : 'Select Preferences',
        onTap: () {
          context.push('/student/meal/${meal.id}');
        },
      ),
      error: (err, _) => MealCard(
        meal: meal,
        actionLabel: isClosed ? 'View Choices' : 'Select Preferences',
        onTap: () {
          context.push('/student/meal/${meal.id}');
        },
      ),
    );
  }
}

class _UpcomingDateExpansionCard extends StatelessWidget {
  final ActionableMealGroup group;

  const _UpcomingDateExpansionCard({required this.group});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: ExpansionTile(
        title: Text(
          group.formatDisplayDate(),
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 16,
          ),
        ),
        subtitle: Text(
          '${group.meals.length} meals scheduled',
          style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
        ),
        children: group.meals.map((meal) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
            child: _StudentMealItemCard(meal: meal),
          );
        }).toList(),
      ),
    );
  }
}
