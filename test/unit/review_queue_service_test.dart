import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rice_smart/core/services/review_queue_service.dart';
import 'package:rice_smart/models/community_report.dart';
import 'package:rice_smart/models/review_sample.dart';

import '../helpers/in_memory_image_store.dart';

void main() {
  late FakeFirebaseFirestore db;
  late InMemoryImageStore images;

  ReviewQueueService build({bool signedIn = true, String uid = 'u1'}) =>
      ReviewQueueService(
        firestore: db,
        auth: MockFirebaseAuth(
          signedIn: signedIn,
          mockUser: MockUser(uid: uid),
        ),
        imageStore: images,
        compress: (_) async => Uint8List.fromList([0xFF, 0xD8, 1]),
      );

  setUp(() {
    db = FakeFirebaseFirestore();
    images = InMemoryImageStore();
  });

  Future<ReviewSample?> enqueue(ReviewQueueService s, {String? image}) =>
      s.enqueue(
        kind: ReportKind.disease,
        aiGuessId: 'rice_blast',
        aiGuessTh: 'โรคไหม้',
        confidence: 0.6,
        localImagePath: image,
      );

  test('enqueue writes exactly the allowed keys and uploads the image',
      () async {
    final sample = await enqueue(build(), image: '/tmp/x.jpg');
    expect(sample, isNotNull);
    final path = 'review_images/u1/${sample!.id}.jpg';
    expect(images.objects.containsKey(path), isTrue);
    final data =
        (await db.collection('review_samples').doc(sample.id).get()).data()!;
    expect(data.keys.toSet(), {
      'uid',
      'kind',
      'aiGuessId',
      'aiGuessTh',
      'confidence',
      'imagePath',
      'status',
      'correctedLabelId',
      'createdAt',
      'reviewedAt',
      'reviewedBy',
    });
    expect(data['uid'], 'u1');
    expect(data['imagePath'], path);
    expect(data['status'], 'pending');
    expect(data['createdAt'], isA<Timestamp>());
    expect(data['correctedLabelId'], isNull);
    expect(data['reviewedBy'], isNull);
  });

  test('imagePath is null when there is no photo or the upload fails',
      () async {
    final noPhoto = await enqueue(build());
    expect(noPhoto!.imagePath, isNull);
    images.failUploads = true;
    final failed = await enqueue(build(), image: '/tmp/x.jpg');
    expect(failed, isNotNull);
    expect(failed!.imagePath, isNull);
  });

  test('returns null and writes nothing when not signed in', () async {
    final s = await enqueue(build(signedIn: false));
    expect(s, isNull);
    expect((await db.collection('review_samples').get()).docs, isEmpty);
  });

  test('label sets status/correctedLabelId/reviewedAt/reviewedBy only',
      () async {
    final sample = (await enqueue(build()))!;
    final admin = build(uid: 'a1');
    await admin.label(sample.id, 'brown_spot');
    final data =
        (await db.collection('review_samples').doc(sample.id).get()).data()!;
    expect(data['status'], 'labeled');
    expect(data['correctedLabelId'], 'brown_spot');
    expect(data['reviewedBy'], 'a1');
    expect(data['reviewedAt'], isA<Timestamp>());
    expect(data['uid'], 'u1');
    expect(data['aiGuessId'], 'rice_blast');
  });

  test('skip marks skipped without a label', () async {
    final sample = (await enqueue(build()))!;
    await build(uid: 'a1').skip(sample.id);
    final data =
        (await db.collection('review_samples').doc(sample.id).get()).data()!;
    expect(data['status'], 'skipped');
    expect(data['correctedLabelId'], isNull);
    expect(data['reviewedBy'], 'a1');
    expect(data['reviewedAt'], isA<Timestamp>());
  });

  test('watchPending only emits pending samples', () async {
    final s = build();
    final a = (await enqueue(s))!;
    final b = (await enqueue(s))!;
    await build(uid: 'a1').skip(a.id);
    final list = await s.watchPending().first;
    expect(list.map((e) => e.id), [b.id]);
    final all = await s.watchAll().first;
    expect(all, hasLength(2));
  });

  test('statsFrom counts pending, today and accuracy', () {
    final now = DateTime(2026, 11, 18, 12);
    ReviewSample mk(
      String id,
      ReviewStatus st, {
      String? corrected,
      DateTime? at,
    }) =>
        ReviewSample(
          id: id,
          kind: ReportKind.disease,
          aiGuessId: 'rice_blast',
          aiGuessTh: 'โรคไหม้',
          confidence: 0.6,
          createdAt: now,
          status: st,
          correctedLabelId: corrected,
          reviewedAt: at,
        );
    final stats = ReviewQueueService.statsFrom(
      [
        mk('1', ReviewStatus.pending),
        mk('2', ReviewStatus.labeled, corrected: 'rice_blast', at: now),
        mk('3', ReviewStatus.labeled, corrected: 'brown_spot', at: now),
        mk(
          '4',
          ReviewStatus.labeled,
          corrected: 'rice_blast',
          at: now.subtract(const Duration(days: 2)),
        ),
        mk('5', ReviewStatus.skipped, at: now),
      ],
      now: now,
    );
    expect(stats.pending, 1);
    expect(stats.labeledToday, 2);
    expect(stats.totalLabeled, 3);
    expect(stats.modelAccuracy, closeTo(2 / 3, 1e-9));
    expect(ReviewQueueService.statsFrom(const []).modelAccuracy, isNull);
  });
}
