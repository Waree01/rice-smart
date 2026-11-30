// Widget tests for the profile screen: everything shown must be real state.
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rice_smart/core/services/auth_service.dart';
import 'package:rice_smart/data/profile_repository.dart';
import 'package:rice_smart/features/admin/providers/admin_providers.dart';
import 'package:rice_smart/features/community/providers/community_providers.dart';
import 'package:rice_smart/features/history/providers/history_providers.dart';
import 'package:rice_smart/features/profile/providers/profile_providers.dart';
import 'package:rice_smart/features/profile/screens/profile_screen.dart';
import 'package:rice_smart/models/community_post.dart';
import 'package:rice_smart/models/community_report.dart';
import 'package:rice_smart/models/diagnosis_record.dart';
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

DiagnosisRecord _rec(String id, ReportKind kind, String label) =>
    DiagnosisRecord(
      id: id,
      kind: kind,
      labelTh: label,
      labelEn: label,
      confidence: 0.9,
      recommendation: '-',
      detectedAt: DateTime.now(),
    );

CommunityPost _post(String id, String author) => CommunityPost(
      id: id,
      authorId: author,
      authorName: 'x',
      text: 't',
      createdAt: DateTime.now(),
    );

Widget _app(FarmerProfile? profile) => ProviderScope(
      overrides: [
        authServiceProvider.overrideWithValue(
          AuthService(
            auth: MockFirebaseAuth(
              signedIn: true,
              mockUser: MockUser(
                uid: 'u1',
                email: 'somchai@example.com',
                displayName: 'สมชาย',
                isEmailVerified: true,
              ),
            ),
            firestore: FakeFirebaseFirestore(),
            onAreaChanged: (_) async {},
          ),
        ),
        profileRepositoryProvider.overrideWithValue(_MemProfileRepo(profile)),
        diagnosisHistoryProvider.overrideWith(
          (ref) async => [
            _rec('1', ReportKind.disease, 'โรคไหม้'),
            _rec('2', ReportKind.disease, 'โรคใบจุด'),
            _rec('3', ReportKind.pest, 'เพลี้ยกระโดด'),
          ],
        ),
        feedPostsProvider.overrideWith(
          (ref) => Stream.value([_post('a', 'u1'), _post('b', 'other')]),
        ),
        unreadAlertCountProvider.overrideWith((ref) async => 2),
      ],
      child: const MaterialApp(home: ProfileScreen()),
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
  testWidgets('shows real profile, account and activity data', (tester) async {
    await tester.pumpWidget(
      _app(
        const FarmerProfile(
          id: 'p',
          name: 'ลุงสมชาย',
          provinceTh: 'สุโขทัย',
          farmSizeRai: 12,
        ),
      ),
    );
    await _pumpFrames(tester);

    expect(find.text('ลุงสมชาย'), findsWidgets);
    expect(find.text('somchai@example.com'), findsOneWidget);
    expect(find.text('จ.สุโขทัย'), findsOneWidget);
    expect(find.text('12 ไร่'), findsOneWidget);
    expect(find.text('2'), findsOneWidget); // disease count
    expect(find.text('1'), findsNWidgets(2)); // pest + own posts
    expect(find.text('ยืนยันอีเมลแล้ว'), findsOneWidget);
    expect(find.text('ยังไม่อ่าน 2 รายการ'), findsOneWidget);

    expect(find.textContaining('08X'), findsNothing);
    expect(find.text('chawna@example.com'), findsNothing);
    expect(find.text('3 แปลง'), findsNothing);
    expect(find.text('24'), findsNothing);
    expect(find.text('คำแนะนำที่ได้รับ'), findsNothing);
    expect(find.text('เริ่มตั้งค่า'), findsNothing);
  });

  testWidgets('null profile shows setup call-to-action', (tester) async {
    await tester.pumpWidget(_app(null));
    await _pumpFrames(tester);

    expect(find.text('เริ่มตั้งค่า'), findsOneWidget);
    expect(find.text('ยังไม่ระบุ'), findsWidgets);
    expect(find.text('ชาวนา'), findsOneWidget);
  });
}
