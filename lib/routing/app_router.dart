import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/auth_provider.dart';
import '../screens/admin/admin_dashboard_screen.dart';
import '../screens/admin/barcode_scanner_screen.dart';
import '../screens/admin/create_meal_screen.dart';
import '../screens/admin/edit_meal_screen.dart';
import '../screens/admin/manage_students_screen.dart';
import '../screens/admin/meal_detail_screen.dart';
import '../screens/admin/menu_management_screen.dart';
import '../screens/admin/ml_insights_screen.dart';
import '../screens/admin/waste_entry_screen.dart';
import '../screens/admin/waste_stats_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/register_hostel_screen.dart';
import '../screens/student/meal_response_screen.dart';
import '../screens/student/student_history_screen.dart';
import '../screens/student/student_home_screen.dart';
import '../screens/student/student_id_card_screen.dart';

class RouterNotifier extends ChangeNotifier {
  final Ref _ref;

  RouterNotifier(this._ref) {
    _ref.listen(authNotifierProvider, (previous, next) {
      notifyListeners();
    });
  }

  String? redirect(BuildContext context, GoRouterState state) {
    final authAsync = _ref.read(authNotifierProvider);
    final session = authAsync.asData?.value;
    final location = state.matchedLocation;
    final isPublicRoute =
        location == '/login' || location == '/register-hostel';

    // Wait during cold session restoration
    if (session != null && !session.initialized) {
      return null;
    }

    // Block public student self-registration links
    if (location == '/register') {
      final u = session?.user;
      if (u == null) return '/login';
      return u.isStaffAdmin ? '/admin' : '/student';
    }

    final user = session?.user;
    if (user == null) {
      return isPublicRoute ? null : '/login';
    }

    if (isPublicRoute) {
      return user.isStaffAdmin ? '/admin' : '/student';
    }

    if (user.isStaffAdmin && location.startsWith('/student')) {
      return '/admin';
    }
    if (!user.isStaffAdmin && location.startsWith('/admin')) {
      return '/student';
    }

    return null;
  }
}

final routerNotifierProvider = Provider<RouterNotifier>((ref) {
  return RouterNotifier(ref);
});

final appRouterProvider = Provider<GoRouter>((ref) {
  final notifier = ref.watch(routerNotifierProvider);

  return GoRouter(
    initialLocation: '/login',
    refreshListenable: notifier,
    redirect: notifier.redirect,
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register-hostel',
        builder: (context, state) => const RegisterHostelScreen(),
      ),
      GoRoute(
        path: '/student',
        builder: (context, state) => const StudentHomeScreen(),
        routes: [
          GoRoute(
            path: 'meal/:mealId',
            builder: (context, state) {
              final mealId = int.tryParse(state.pathParameters['mealId'] ?? '') ?? 0;
              return MealResponseScreen(mealId: mealId);
            },
          ),
          GoRoute(
            path: 'history',
            builder: (context, state) => const StudentHistoryScreen(),
          ),
          GoRoute(
            path: 'id-card',
            builder: (context, state) => const StudentIdCardScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/admin',
        builder: (context, state) => const AdminDashboardScreen(),
        routes: [
          GoRoute(
            path: 'menu',
            builder: (context, state) => const MenuManagementScreen(),
            routes: [
              GoRoute(
                path: 'create',
                builder: (context, state) => const CreateMealScreen(),
              ),
              GoRoute(
                path: ':mealId/edit',
                builder: (context, state) {
                  final mealId =
                      int.tryParse(state.pathParameters['mealId'] ?? '') ?? 0;
                  return EditMealScreen(mealId: mealId);
                },
              ),
            ],
          ),
          GoRoute(
            path: 'meal/:mealId',
            builder: (context, state) {
              final mealId = int.tryParse(state.pathParameters['mealId'] ?? '') ?? 0;
              return MealDetailScreen(mealId: mealId);
            },
          ),
          GoRoute(
            path: 'scan/:mealId',
            builder: (context, state) {
              final mealId = int.tryParse(state.pathParameters['mealId'] ?? '') ?? 0;
              return BarcodeScannerScreen(mealId: mealId);
            },
          ),
          GoRoute(
            path: 'waste/:mealId',
            builder: (context, state) {
              final mealId = int.tryParse(state.pathParameters['mealId'] ?? '') ?? 0;
              return WasteEntryScreen(mealId: mealId);
            },
          ),
          GoRoute(
            path: 'statistics',
            builder: (context, state) => const WasteStatsScreen(),
          ),
          GoRoute(
            path: 'ml-insights',
            builder: (context, state) => const MlInsightsScreen(),
          ),
          GoRoute(
            path: 'students',
            builder: (context, state) => const ManageStudentsScreen(),
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Text('Page not found: ${state.error}'),
      ),
    ),
  );
});
