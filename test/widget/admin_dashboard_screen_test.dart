// Widget tests for the admin dashboard: the logout action must sign the
// user out and land on the admin login page.
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:rice_smart/core/services/auth_service.dart';
import 'package:rice_smart/core/services/review_queue_service.dart';
import 'package:rice_smart/data/profile_repository.dart';
import 'package:rice_smart/features/admin/providers/admin_providers.dart';
import 'package:rice_smart/features/admin/screens/admin_dashboard_screen.dart';
import 'package:rice_smart/features/community/providers/community_providers.dart';
import 'package:rice_smart/features/profile/providers/profile_providers.dart';
import 'package:rice_smart/models/app_user.dart';
import 'package:rice_smart/models/community_report.dart';
import 'package:rice_smart/models/farmer_profile.dart';
import 'package:rice_smart/models/training_sample.dart';

class _MemProfileRepo extends ProfileRepository {
  FarmerProfile? _p;
  _MemProfileRepo(this._p);
  @override
  Future<FarmerProfile?> load() async => _p;
  @override
  Future<void> save(FarmerProfile profile) async => _p = profile;
  @override
  Future<void> clear() async => _p = null;
  FarmerProfile? get current => _p;
}

void main() {
  late MockFirebaseAuth mockAuth;
  late _MemProfileRepo repo;

  Widget app() {
    mockAuth = MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(uid: 'admin1', email: 'admin@example.com'),
    );
    repo = _MemProfileRepo(
      const FarmerProfile(
        id: 'p1',
        name: 'แอดมิน',
        role: 'admin',
      ),
    );
    final router = GoRouter(
      initialLocation: '/admin',
      routes: [
        GoRoute(
          path: '/admin',
          builder: (_, __) => const AdminDashboardScreen(),
        ),
        GoRoute(
          path: '/admin/login',
          builder: (_, __) => const Scaffold(body: Text('LOGIN PAGE')),
        ),
      ],
    );
    return ProviderScope(
      overrides: [
        authServiceProvider.overrideWithValue(
          AuthService(
            auth: mockAuth,
            firestore: FakeFirebaseFirestore(),
            onAreaChanged: (_) async {},
            onUnsubscribeAll: () async {},
          ),
        ),
        profileRepositoryProvider.overrideWithValue(repo),
        reviewStatsProvider.overrideWith(
          (ref) => const AsyncValue.data(
            ReviewStats(pending: 3, labeledToday: 1, totalLabeled: 10),
          ),
        ),
        usersProvider.overrideWith((ref) => Stream.value(const <AppUser>[])),
        outbreakClustersProvider.overrideWith(
          (ref) => Stream.value(const <OutbreakCluster>[]),
        ),
        trainingSamplesProvider.overrideWith(
          (ref) => Stream.value(const <TrainingSample>[]),
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  testWidgets('shows a logout action in the app bar', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.byTooltip('ออกจากระบบ'), findsOneWidget);
  });

  testWidgets('cancelling the dialog keeps the user signed in', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('ออกจากระบบ'));
    await tester.pumpAndSettle();
    expect(find.text('ต้องการออกจากระบบแอดมินใช่ไหมครับ?'), findsOneWidget);
    await tester.tap(find.text('ยกเลิก'));
    await tester.pumpAndSettle();
    expect(mockAuth.currentUser, isNotNull);
    expect(find.text('LOGIN PAGE'), findsNothing);
  });

  testWidgets('confirming signs out and returns to the admin login page',
      (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('ออกจากระบบ'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'ออกจากระบบ'));
    await tester.pumpAndSettle();
    expect(mockAuth.currentUser, isNull);
    expect(repo.current?.role, 'user');
    expect(find.text('LOGIN PAGE'), findsOneWidget);
  });
}
