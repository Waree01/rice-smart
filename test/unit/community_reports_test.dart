import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rice_smart/core/services/community_reports_service.dart';
import 'package:rice_smart/models/community_report.dart';

void main() {
  late FakeFirebaseFirestore db;
  late CommunityReportsService service;

  CommunityReportsService build({bool signedIn = true}) =>
      CommunityReportsService(
        firestore: db,
        auth: MockFirebaseAuth(
          signedIn: signedIn,
          mockUser: MockUser(uid: 'u1'),
        ),
      );

  setUp(() {
    db = FakeFirebaseFirestore();
    service = build();
  });

  Future<CommunityReport?> submit({
    String id = 'rice_blast',
    double conf = 0.9,
  }) =>
      service.submit(
        kind: ReportKind.disease,
        conditionId: id,
        conditionNameTh: 'โรคไหม้',
        confidence: conf,
        lat: 17.006,
        lon: 99.823,
        provinceTh: 'สุโขทัย',
      );

  test('submit writes a deterministic id with geohash5/4', () async {
    final r = await submit();
    expect(r, isNotNull);
    final utcDay = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 86400000;
    expect(r!.id, 'u1_rice_blast_$utcDay');
    final snap = await db.collection('reports').doc(r.id).get();
    expect(snap.exists, isTrue);
    expect(snap['uid'], 'u1');
    expect((snap['geohash5'] as String), hasLength(5));
    expect(snap['geohash4'], (snap['geohash5'] as String).substring(0, 4));
    expect(snap['provinceTh'], 'สุโขทัย');
  });

  test('report document has exactly the allowed keys', () async {
    final r = await submit();
    final data = (await db.collection('reports').doc(r!.id).get()).data()!;
    expect(
      data.keys.toSet(),
      {
        'uid',
        'kind',
        'conditionId',
        'conditionNameTh',
        'confidence',
        'geohash5',
        'geohash4',
        'provinceTh',
        'reportedAt',
      },
    );
  });

  test('provinceTh may be null', () async {
    final r = await service.submit(
      kind: ReportKind.pest,
      conditionId: 'brown_planthopper',
      conditionNameTh: 'เพลี้ยกระโดด',
      confidence: 0.9,
      lat: 17.006,
      lon: 99.823,
    );
    final data = (await db.collection('reports').doc(r!.id).get()).data()!;
    expect(data['provinceTh'], isNull);
    expect(data.containsKey('provinceTh'), isTrue);
  });

  test('skips healthy and low-confidence', () async {
    expect(await submit(id: 'healthy'), isNull);
    expect(await submit(conf: 0.5), isNull);
    expect((await db.collection('reports').get()).docs, isEmpty);
  });

  test('returns null when signed out', () async {
    service = build(signedIn: false);
    expect(await submit(), isNull);
    expect((await db.collection('reports').get()).docs, isEmpty);
  });

  test('two submits same day same condition -> one doc', () async {
    await submit();
    await submit(conf: 0.95);
    expect((await db.collection('reports').get()).docs, hasLength(1));
  });

  test('clusters() parses docs, newest first', () async {
    final now = DateTime.now();
    await db.collection('clusters').doc('w4rq1_rice_blast').set({
      'conditionId': 'rice_blast',
      'conditionNameTh': 'โรคไหม้',
      'kind': 'disease',
      'geohash5': 'w4rq1',
      'centerLat': 14.07,
      'centerLng': 100.62,
      'cellCount': 2,
      'reportCount': 3,
      'level': 'hot',
      'provinceTh': 'ปทุมธานี',
      'firstReport': Timestamp.fromDate(now.subtract(const Duration(days: 3))),
      'lastReport': Timestamp.fromDate(now),
    });
    await db.collection('clusters').doc('w4rq2_tungro').set({
      'conditionId': 'tungro',
      'conditionNameTh': 'ทังโก',
      'geohash5': 'w4rq2',
      'centerLat': 14.1,
      'centerLng': 100.6,
      'reportCount': 2,
      'level': 'watch',
      'firstReport': Timestamp.fromDate(now),
      'lastReport': Timestamp.fromDate(now.subtract(const Duration(days: 1))),
    });
    final list = await service.clusters();
    expect(list, hasLength(2));
    expect(list.first.conditionId, 'rice_blast');
    expect(list.first.isHot, isTrue);
    expect(list.first.reportCount, 3);
    expect(list.last.isHot, isFalse);
    expect(list.last.kind, ReportKind.disease);
  });
}
