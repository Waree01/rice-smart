// Widget tests for the edit profile screen.
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rice_smart/core/services/auth_service.dart';
import 'package:rice_smart/data/profile_repository.dart';
import 'package:rice_smart/features/profile/providers/profile_providers.dart';
import 'package:rice_smart/features/profile/screens/edit_profile_screen.dart';
import 'package:rice_smart/models/farmer_profile.dart';

class _MemProfileRepo extends ProfileRepository {
  FarmerProfile? _p;
  _MemProfileRepo(this._p);
  @override
  Future<FarmerProfile?> load() async => _p;
  @override
  Future<void> save(FarmerProfile profile) async => _p = profile;
  @override
  Future<void> clear() async => _p = null;
}

Widget _app() => ProviderScope(
      overrides: [
        authServiceProvider.overrideWithValue(
          AuthService(
            auth: MockFirebaseAuth(
              signedIn: true,
              mockUser: MockUser(uid: 'u1', email: 'somchai@example.com'),
            ),
            firestore: FakeFirebaseFirestore(),
            onAreaChanged: (_) async {},
          ),
        ),
        profileRepositoryProvider.overrideWithValue(
          _MemProfileRepo(
            const FarmerProfile(
              id: 'p',
              name: 'ลุงสมชาย',
              provinceTh: 'สุโขทัย',
              farmSizeRai: 12,
            ),
          ),
        ),
      ],
      // The form seeds its fields in initState, so wait for the async profile
      // load (as the real app already has) before building it.
      child: MaterialApp(
        home: Consumer(
          builder: (context, ref, _) =>
              ref.watch(profileControllerProvider) == null
                  ? const SizedBox()
                  : const EditProfileScreen(),
        ),
      ),
    );

Future<void> _pumpFrames(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 3200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('shows seeded form, switches language, confirms clear',
      (tester) async {
    await tester.pumpWidget(_app());
    await _pumpFrames(tester);

    expect(find.text('แก้ไขโปรไฟล์'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is EditableText && w.controller.text == 'ลุงสมชาย',
      ),
      findsOneWidget,
    );
    expect(find.text('ไทย'), findsOneWidget);
    expect(find.text('English'), findsWidgets);
    expect(find.text('ล้างข้อมูลโปรไฟล์'), findsOneWidget);
    expect(find.text('บันทึก'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);

    await tester.tap(find.text('English').first);
    await tester.pump();
    expect(
      find.descendant(
        of: find.widgetWithText(InkWell, 'English'),
        matching: find.byIcon(Icons.check_circle),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('ล้างข้อมูลโปรไฟล์'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.text('ชื่อ จังหวัด ขนาดแปลง และตำแหน่งที่บันทึกในเครื่องจะถูกลบ'),
      findsOneWidget,
    );
    await tester.tap(find.text('ยกเลิก'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('ล้างข้อมูลโปรไฟล์?'), findsNothing);
  });
}
