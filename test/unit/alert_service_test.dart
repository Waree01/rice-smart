import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rice_smart/core/services/alert_service.dart';
import 'package:rice_smart/models/community_report.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late FakeFirebaseFirestore db;
  late AlertService service;

  // Pathum Thani cluster.
  final cluster = OutbreakCluster(
    id: 'w4rq1_rice_blast',
    conditionId: 'rice_blast',
    conditionNameTh: 'โรคไหม้ข้าว',
    kind: ReportKind.disease,
    geohash5: 'w4rq1',
    centerLat: 14.07,
    centerLng: 100.62,
    cellCount: 3,
    reportCount: 4,
    level: ClusterLevel.hot,
    firstReport: DateTime.now(),
    lastReport: DateTime.now(),
    provinceTh: 'ปทุมธานี',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = FakeFirebaseFirestore();
    service = AlertService(
      firestore: db,
      auth: MockFirebaseAuth(
        signedIn: true,
        mockUser: MockUser(uid: 'admin1'),
      ),
    );
  });

  test('broadcast writes intersecting target cells and +14d expiry', () async {
    final a = await service.broadcast(
      cluster: cluster,
      areaLabel: 'คลองหลวง',
      message: 'ทดสอบ',
    );
    final snap = await db.collection('alerts').doc(a.id).get();
    final cells = snap['targetGeohash4'] as List;
    expect(cells.length, inInclusiveRange(1, 4));
    expect(cells.toSet(), hasLength(cells.length));
    expect(snap['createdBy'], 'admin1');
    expect(snap['active'], true);
    expect(snap['radiusKm'], 5);
    final exp = (snap['expiresAt'] as Timestamp).toDate();
    final diff = exp.difference(DateTime.now());
    expect(diff.inHours, inInclusiveRange(14 * 24 - 1, 14 * 24));
  });

  test('activeFor filters by distance', () async {
    await service.broadcast(cluster: cluster, areaLabel: 'x', message: 'm');
    // Near Pathum Thani.
    expect(
      await service.activeFor(lat: 14.08, lon: 100.63),
      hasLength(1),
    );
    // Sukhothai is far away.
    expect(await service.activeFor(lat: 17.006, lon: 99.823), isEmpty);
  });

  test('activeFor falls back to province without coordinates', () async {
    await service.broadcast(cluster: cluster, areaLabel: 'x', message: 'm');
    expect(await service.activeFor(provinceTh: 'ปทุมธานี'), hasLength(1));
    expect(await service.activeFor(provinceTh: 'สุโขทัย'), isEmpty);
    expect(await service.activeFor(), isEmpty);
  });

  test('expired and dismissed alerts are excluded', () async {
    final a = await service.broadcast(
      cluster: cluster,
      areaLabel: 'x',
      message: 'm',
    );
    await db.collection('alerts').add({
      'conditionId': 'old',
      'active': true,
      'centerLat': 14.07,
      'centerLng': 100.62,
      'radiusKm': 5,
      'expiresAt':
          Timestamp.fromDate(DateTime.now().subtract(const Duration(days: 1))),
      'broadcastAt': Timestamp.fromDate(DateTime.now()),
    });
    expect((await service.active()).map((e) => e.id), [a.id]);
    expect(await service.hasActiveFor('rice_blast', 'w4rq1'), isTrue);
    expect(await service.hasActiveFor('rice_blast', 'zzzzz'), isFalse);
    await service.dismiss(a.id);
    expect(await service.active(), isEmpty);
  });

  test('read tracking', () async {
    final a = await service.broadcast(
      cluster: cluster,
      areaLabel: 'x',
      message: 'm',
    );
    final list = await service.active();
    expect(await service.unreadCount(list), 1);
    await service.markAllRead(list);
    expect(await service.unreadCount(list), 0);
    expect(await service.readIds(), {a.id});
  });
}
