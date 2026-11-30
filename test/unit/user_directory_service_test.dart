import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rice_smart/core/services/user_directory_service.dart';
import 'package:rice_smart/models/app_user.dart';

void main() {
  late FakeFirebaseFirestore db;
  late List<(String, bool)> calls;
  late UserDirectoryService service;

  setUp(() async {
    db = FakeFirebaseFirestore();
    calls = [];
    service = UserDirectoryService(
      firestore: db,
      setAdminRole: (uid, admin) async => calls.add((uid, admin)),
    );
    await db.collection('users').doc('u1').set({
      'displayName': 'ลุงสมชาย',
      'email': 'somchai@example.com',
      'role': 'farmer',
      'provinceTh': 'สุโขทัย',
    });
    await db.collection('users').doc('a1').set({
      'displayName': 'วิทยา',
      'email': 'wittaya@example.com',
      'role': 'admin',
      'status': 'suspended',
      'labelCount': 12,
    });
  });

  test('watchAll maps users docs ordered by displayName', () async {
    final users = await service.watchAll().first;
    expect(users, hasLength(2));
    final byId = {for (final u in users) u.id: u};
    final farmer = byId['u1']!;
    expect(farmer.name, 'ลุงสมชาย');
    expect(farmer.email, 'somchai@example.com');
    expect(farmer.role, UserRole.user);
    expect(farmer.status, UserStatus.active); // missing status = active
    expect(farmer.labelCount, 0);
    final admin = byId['a1']!;
    expect(admin.role, UserRole.admin);
    expect(admin.status, UserStatus.suspended);
    expect(admin.labelCount, 12);
  });

  test('setRole calls the callable with (uid, admin)', () async {
    await service.setRole('u1', UserRole.admin);
    await service.setRole('a1', UserRole.user);
    expect(calls, [('u1', true), ('a1', false)]);
  });

  test('setRole propagates callable failures', () {
    final failing = UserDirectoryService(
      firestore: db,
      setAdminRole: (_, __) async => throw StateError('permission-denied'),
    );
    expect(() => failing.setRole('u1', UserRole.admin), throwsStateError);
  });

  test('setStatus writes users/{uid}.status', () async {
    await service.setStatus('u1', UserStatus.suspended);
    final snap = await db.collection('users').doc('u1').get();
    expect(snap['status'], 'suspended');
    await service.setStatus('u1', UserStatus.active);
    expect((await db.collection('users').doc('u1').get())['status'], 'active');
  });
}
