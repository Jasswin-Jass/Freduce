import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodwaste_reduction/models/profile.dart';
import 'package:foodwaste_reduction/providers/auth_provider.dart';
import 'package:foodwaste_reduction/providers/meal_provider.dart';
import 'package:foodwaste_reduction/providers/profile_provider.dart';
import 'package:foodwaste_reduction/routing/app_router.dart';
import 'package:go_router/go_router.dart';

class _FakeAuthNotifier extends AuthNotifier {
  final AuthSessionState _initial;
  _FakeAuthNotifier(this._initial);

  @override
  AsyncValue<AuthSessionState> build() => AsyncValue.data(_initial);
}

void main() {
  const studentProfile = Profile(
    id: 'student-123',
    email: '25bcm539@freduce.edu',
    fullName: 'Student Test',
    role: 'student',
    rollNumber: '25BCM539',
    barcodeValue: '25BCM539',
  );

  const adminProfile = Profile(
    id: 'admin-123',
    email: 'admin@freduce.edu',
    fullName: 'Admin Test',
    role: 'staff_admin',
  );

  Future<GoRouter> pumpRouter(
    WidgetTester tester, {
    required AuthSessionState session,
  }) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    late GoRouter router;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authNotifierProvider.overrideWith(() => _FakeAuthNotifier(session)),
          currentProfileProvider.overrideWith((ref) => Future.value(session.user)),
          coursesListProvider.overrideWith((ref) => Future.value([])),
          studyYearsListProvider.overrideWith((ref) => Future.value([])),
          actionableMealGroupsProvider.overrideWith((ref) => Future.value([])),
          todayMealsProvider.overrideWith((ref) => Future.value([])),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            router = ref.watch(appRouterProvider);
            return MaterialApp.router(routerConfig: router);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  group('Router Authentication & Role Guard Tests (FastAPI JWT)', () {
    testWidgets('Unauthenticated user stays on /login, /register redirects to /login, /register-hostel works', (tester) async {
      final router = await pumpRouter(
        tester,
        session: const AuthSessionState(initialized: true),
      );
      expect(router.routerDelegate.currentConfiguration.uri.path, equals('/login'));

      router.go('/register');
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, equals('/login'));

      router.go('/register-hostel');
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, equals('/register-hostel'));

      router.go('/admin');
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, equals('/login'));
    });

    testWidgets('Authenticated student is sent to /student and blocked from /admin and /admin/students', (tester) async {
      final router = await pumpRouter(
        tester,
        session: const AuthSessionState(initialized: true, user: studentProfile),
      );
      expect(router.routerDelegate.currentConfiguration.uri.path, equals('/student'));

      router.go('/admin');
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, equals('/student'));

      router.go('/admin/students');
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, equals('/student'));
    });

    testWidgets('Authenticated staff_admin is sent to /admin and blocked from /student', (tester) async {
      final router = await pumpRouter(
        tester,
        session: const AuthSessionState(initialized: true, user: adminProfile),
      );
      expect(router.routerDelegate.currentConfiguration.uri.path, equals('/admin'));

      router.go('/student');
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, equals('/admin'));
    });
  });
}
