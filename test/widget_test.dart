// Widget smoke tests.
//
// The dashboard reads SharedPreferences in `initState` and the weather
// provider fires an HTTP request. We pre-seed SharedPreferences so the
// dashboard doesn't redirect to onboarding, and we only pump a couple of
// frames instead of `pumpAndSettle()` to avoid waiting on the network
// future. The weather provider's error path falls back to synthetic
// data, so a failed HTTP call does not crash the tree.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rice_smart/app.dart';
import 'package:rice_smart/core/constants/app_constants.dart';
import 'package:rice_smart/core/services/auth_service.dart';
import 'package:rice_smart/data/profile_repository.dart';
import 'package:rice_smart/features/profile/providers/profile_providers.dart';
import 'package:rice_smart/models/farmer_profile.dart';
import 'package:rice_smart/features/onboarding/screens/signup_screen.dart';

/// Signed-in mock auth so the router guard lets us through (no real Firebase).
final _authOverride = authServiceProvider.overrideWithValue(
  AuthService(
    auth: MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(uid: 'test', email: 't@t.com'),
    ),
    firestore: FakeFirebaseFirestore(),
    onAreaChanged: (_) async {},
  ),
);

/// In-memory repo: sqflite has no native backend in unit tests.
class _MemProfileRepo extends ProfileRepository {
  FarmerProfile? _p;
  @override
  Future<FarmerProfile?> load() async => _p;
  @override
  Future<void> save(FarmerProfile profile) async => _p = profile;
  @override
  Future<void> clear() async => _p = null;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      AppConstants.onboardingKey: true,
    });
  });

  testWidgets('Dashboard renders Nong Khao Hom entry and feature cards',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          _authOverride,
          profileRepositoryProvider.overrideWithValue(_MemProfileRepo()),
        ],
        child: const RiceSmartApp(),
      ),
    );
    // A few frames are enough — avoid pumpAndSettle so pending HTTP
    // futures don't block the test.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.textContaining('น้องข้าวหอม'), findsWidgets);
    expect(find.text('ถามโรคข้าว'), findsOneWidget);
    expect(find.text('ถามศัตรูพืช'), findsOneWidget);
    expect(find.text('ถามน้องข้าวหอม'), findsOneWidget);
  });

  testWidgets('Signup screen renders RiceSmart brand and auth form',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          _authOverride,
          profileRepositoryProvider.overrideWithValue(_MemProfileRepo()),
        ],
        child: const MaterialApp(home: SignupScreen()),
      ),
    );
    await tester.pump();

    expect(find.text('RiceSmart'), findsOneWidget);
    expect(find.text('สมัครสมาชิก'), findsWidgets);
    expect(find.text('เข้าสู่ระบบ'), findsWidgets);
    expect(find.text('Facebook'), findsNothing);
  });
}
