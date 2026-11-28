import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rice_smart/core/services/training_data_service.dart';
import 'package:rice_smart/models/community_report.dart';
import 'package:rice_smart/models/training_sample.dart';

import '../helpers/in_memory_image_store.dart';

void main() {
  late FakeFirebaseFirestore db;
  late InMemoryImageStore images;
  late TrainingDataService service;

  setUp(() {
    db = FakeFirebaseFirestore();
    images = InMemoryImageStore();
    service = TrainingDataService(
      firestore: db,
      imageStore: images,
      compress: (_) async => Uint8List.fromList([0xFF, 0xD8, 1]),
    );
  });

  test('add writes the doc and uploads training_images/{id}.jpg', () async {
    final s = await service.add(
      kind: ReportKind.disease,
      labelId: 'rice_blast',
      localImagePath: '/tmp/a.jpg',
      note: 'ใบไหม้',
    );
    expect(images.objects.keys, ['training_images/${s.id}.jpg']);
    final data =
        (await db.collection('training_samples').doc(s.id).get()).data()!;
    expect(data['labelId'], 'rice_blast');
    expect(data['imagePath'], 'training_images/${s.id}.jpg');
    expect(data['source'], 'manual');
    expect(data['createdAt'], isA<Timestamp>());
    expect(data['updatedAt'], isA<Timestamp>());
    expect(data.keys.toSet(), {
      'kind',
      'labelId',
      'imagePath',
      'note',
      'source',
      'createdAt',
      'updatedAt',
    });
  });

  test('add throws when the image upload fails', () async {
    images.failUploads = true;
    expect(
      () => service.add(
        kind: ReportKind.pest,
        labelId: 'brown_planthopper',
        localImagePath: '/tmp/a.jpg',
      ),
      throwsStateError,
    );
  });

  test('update changes only passed fields and replaces the image', () async {
    final s = await service.add(
      kind: ReportKind.disease,
      labelId: 'rice_blast',
    );
    await service.update(
      s.id,
      labelId: 'brown_spot',
      localImagePath: '/tmp/b.jpg',
    );
    final data =
        (await db.collection('training_samples').doc(s.id).get()).data()!;
    expect(data['labelId'], 'brown_spot');
    expect(data['kind'], 'disease');
    expect(data['imagePath'], 'training_images/${s.id}.jpg');
    expect(images.objects, hasLength(1));
  });

  test('delete removes the doc and its own image only', () async {
    final s = await service.add(
      kind: ReportKind.disease,
      labelId: 'rice_blast',
      localImagePath: '/tmp/a.jpg',
    );
    await service.delete(s.id);
    expect((await db.collection('training_samples').get()).docs, isEmpty);
    expect(images.objects, isEmpty);

    // A review-sourced sample keeps the shared review image.
    images.objects['review_images/u1/r1.jpg'] = Uint8List(1);
    await db.collection('training_samples').doc('r1').set({
      'kind': 'disease',
      'labelId': 'rice_blast',
      'imagePath': 'review_images/u1/r1.jpg',
      'source': 'review',
    });
    await service.delete('r1');
    expect(images.objects.containsKey('review_images/u1/r1.jpg'), isTrue);
  });

  test('watchAll maps docs; countsFrom groups by label', () async {
    await service.add(kind: ReportKind.disease, labelId: 'rice_blast');
    await service.add(kind: ReportKind.disease, labelId: 'rice_blast');
    await service.add(kind: ReportKind.pest, labelId: 'brown_planthopper');
    final list = await service.watchAll().first;
    expect(list, hasLength(3));
    expect(list.first.source, TrainingSource.manual);
    expect(TrainingDataService.countsFrom(list), {
      'rice_blast': 2,
      'brown_planthopper': 1,
    });
  });
}
