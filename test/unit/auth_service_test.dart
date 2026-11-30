import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rice_smart/core/services/auth_service.dart';

void main() {
  late FakeFirebaseFirestore db;
  late List<String> subscribed;
  late int unsubscribeCalls;

  AuthService build(MockFirebaseAuth auth) => AuthService(
        auth: auth,
        firestore: db,
        onAreaChanged: (g) async => subscribed.add(g),
        onUnsubscribeAll: () async => unsubscribeCalls++,
      );

  setUp(() {
    db = FakeFirebaseFirestore();
    subscribed = [];
    unsubscribeCalls = 0;
  });

  test('signUp creates users doc with role farmer', () async {
    final auth = MockFirebaseAuth();
    final user = await build(auth).signUp('a@b.com', 'secret1', 'ลุงสมชาย');
    final doc = await db.collection('users').doc(user.uid).get();
    expect(doc.data()!['role'], 'farmer');
    expect(doc.data()!['displayName'], 'ลุงสมชาย');
    expect(doc.data()!['email'], 'a@b.com');
  });

  test('isAdmin is false by default and true with admin claim', () async {
    final plain = MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(uid: 'u1', email: 'a@b.com'),
    );
    expect(await build(plain).isAdmin(forceRefresh: true), isFalse);

    final admin = MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(
        uid: 'u2',
        email: 'x@y.com',
        customClaim: {'admin': true},
      ),
    );
    expect(await build(admin).isAdmin(forceRefresh: true), isTrue);
  });

  test('syncProfileLocation writes geohash5/geohash4 and subscribes', () async {
    final auth = MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(uid: 'u1', email: 'a@b.com'),
    );
    await build(auth).syncProfileLocation(
      lat: 13.7563,
      lon: 100.5018,
      provinceTh: 'กรุงเทพมหานคร',
    );
    final data = (await db.collection('users').doc('u1').get()).data()!;
    expect((data['geohash5'] as String).length, 5);
    expect(data['geohash4'], (data['geohash5'] as String).substring(0, 4));
    expect(data['provinceTh'], 'กรุงเทพมหานคร');
    expect(subscribed, [data['geohash4']]);
  });

  test('signIn re-subscribes from users/{uid}.geohash4', () async {
    final auth = MockFirebaseAuth(mockUser: MockUser(uid: 'u1'));
    await db.collection('users').doc('u1').set({'geohash4': 'w4rq'});
    await build(auth).signIn('a@b.com', 'secret1');
    expect(subscribed, ['w4rq']);
  });

  test('signIn without geohash4 does not subscribe', () async {
    final auth = MockFirebaseAuth(mockUser: MockUser(uid: 'u1'));
    await build(auth).signIn('a@b.com', 'secret1');
    expect(subscribed, isEmpty);
  });

  test('signOut unsubscribes from topics and clears adminClaim', () async {
    final auth = MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(uid: 'u2', customClaim: {'admin': true}),
    );
    final service = build(auth);
    expect(await service.isAdmin(forceRefresh: true), isTrue);
    expect(service.adminClaim.value, isTrue);
    await service.signOut();
    expect(unsubscribeCalls, 1);
    expect(auth.currentUser, isNull);
    expect(service.adminClaim.value, isFalse);
  });

  test('adminClaim follows idTokenChanges', () async {
    final auth = MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(uid: 'u2', customClaim: {'admin': true}),
    );
    final service = build(auth);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(service.adminClaim.value, isTrue);
    await auth.signOut();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(service.adminClaim.value, isFalse);
  });

  test('syncProvince deletes geohash fields and unsubscribes', () async {
    final auth = MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(uid: 'u1'),
    );
    await db.collection('users').doc('u1').set({
      'geohash5': 'w4rq1',
      'geohash4': 'w4rq',
    });
    await build(auth).syncProvince('ปทุมธานี');
    final data = (await db.collection('users').doc('u1').get()).data()!;
    expect(data['provinceTh'], 'ปทุมธานี');
    expect(data.containsKey('geohash5'), isFalse);
    expect(data.containsKey('geohash4'), isFalse);
    expect(unsubscribeCalls, 1);
  });

  test('error codes map to Thai messages', () {
    expect(
      AuthService.messageForCode('email-already-in-use'),
      contains('อีเมล'),
    );
    expect(
      AuthService.messageForCode('wrong-password'),
      contains('ไม่ถูกต้อง'),
    );
  });
}
