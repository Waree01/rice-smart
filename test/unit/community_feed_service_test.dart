import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rice_smart/core/services/community_feed_service.dart';

import '../helpers/in_memory_image_store.dart';

void main() {
  late FakeFirebaseFirestore db;
  late InMemoryImageStore images;

  CommunityFeedService build({bool signedIn = true, String uid = 'u1'}) =>
      CommunityFeedService(
        firestore: db,
        auth: MockFirebaseAuth(
          signedIn: signedIn,
          mockUser: MockUser(uid: uid),
        ),
        imageStore: images,
        compress: (_) async => Uint8List.fromList([0xFF, 0xD8, 1]),
      );

  Future<Map<String, dynamic>> doc(String id) async =>
      (await db.collection('posts').doc(id).get()).data()!;

  setUp(() {
    db = FakeFirebaseFirestore();
    images = InMemoryImageStore();
  });

  test('submit takes authorId from auth and writes the exact key set',
      () async {
    final post = await build().submit(
      authorName: 'ลุงสมชาย',
      text: ' สวัสดี ',
      provinceTh: 'สุโขทัย',
      localImagePath: '/tmp/a.jpg',
    );
    expect(post.authorId, 'u1');
    final data = await doc(post.id);
    expect(data['authorId'], 'u1');
    expect(data['text'], 'สวัสดี');
    expect(data['imagePath'], 'post_images/u1/${post.id}.jpg');
    expect(images.objects.containsKey('post_images/u1/${post.id}.jpg'), isTrue);
    expect(data['isOfficial'], false);
    expect(data['likedBy'], isEmpty);
    expect(data['comments'], isEmpty);
    expect(data['createdAt'], isA<Timestamp>());
    expect(data.keys.toSet(), {
      'authorId',
      'authorName',
      'provinceTh',
      'text',
      'imagePath',
      'isOfficial',
      'createdAt',
      'updatedAt',
      'likedBy',
      'comments',
    });
  });

  test('submit throws when not signed in', () {
    expect(
      () => build(signedIn: false).submit(authorName: 'x', text: 'y'),
      throwsStateError,
    );
  });

  test('postAnnouncement is official', () async {
    final post = await build().postAnnouncement(
      conditionNameTh: 'โรคไหม้',
      message: 'ระวัง',
      provinceTh: 'พิจิตร',
    );
    final data = await doc(post.id);
    expect(data['isOfficial'], true);
    expect(data['authorName'], 'ประกาศจากเจ้าหน้าที่');
    expect(data['text'], contains('โรคไหม้'));
  });

  test('setLike adds then removes the own uid, idempotently', () async {
    final service = build();
    final post = await service.submit(authorName: 'a', text: 'hi');
    await service.setLike(post.id, liked: true);
    await service.setLike(post.id, liked: true);
    expect((await doc(post.id))['likedBy'], ['u1']);
    await build(uid: 'u2').setLike(post.id, liked: true);
    expect((await doc(post.id))['likedBy'], ['u1', 'u2']);
    await service.setLike(post.id, liked: false);
    expect((await doc(post.id))['likedBy'], ['u2']);
    final posts = await service.watch().first;
    expect(posts.single.likeCount, 1);
    expect(posts.single.isLikedBy('u2'), isTrue);
    expect(posts.single.isLikedBy('u1'), isFalse);
  });

  test('addComment appends a map with the required keys', () async {
    final service = build();
    final post = await service.submit(authorName: 'a', text: 'hi');
    await service.addComment(post.id, authorName: 'ป้านิด', text: ' ดีจ้า ');
    final comments = (await doc(post.id))['comments'] as List<dynamic>;
    expect(comments, hasLength(1));
    final c = comments.single as Map<String, dynamic>;
    expect(
      c.keys.toSet(),
      {'id', 'authorId', 'authorName', 'text', 'createdAt'},
    );
    expect(c['authorId'], 'u1');
    expect(c['text'], 'ดีจ้า');
    expect(c['createdAt'], isA<Timestamp>());
    final parsed = (await service.watch().first).single.comments;
    expect(parsed.single.authorName, 'ป้านิด');
  });

  test('updatePost edits text, removes the image and stamps updatedAt',
      () async {
    final service = build();
    final post = await service.submit(
      authorName: 'a',
      text: 'old',
      localImagePath: '/tmp/a.jpg',
    );
    await service.updatePost(post.id, text: 'new', removeImage: true);
    final data = await doc(post.id);
    expect(data['text'], 'new');
    expect(data['imagePath'], isNull);
    expect(data['updatedAt'], isA<Timestamp>());
    expect(images.objects, isEmpty);
  });

  test('updatePost with a new photo uploads it', () async {
    final service = build();
    final post = await service.submit(authorName: 'a', text: 'old');
    await service.updatePost(
      post.id,
      text: 'old',
      localImagePath: '/tmp/b.jpg',
    );
    expect((await doc(post.id))['imagePath'], 'post_images/u1/${post.id}.jpg');
  });

  test('delete removes the post and its image', () async {
    final service = build();
    final post = await service.submit(
      authorName: 'a',
      text: 'bye',
      localImagePath: '/tmp/a.jpg',
    );
    await service.delete(post.id);
    expect((await db.collection('posts').get()).docs, isEmpty);
    expect(images.objects, isEmpty);
  });

  test('watch streams the posts as models', () async {
    final service = build();
    await service.submit(authorName: 'a', text: 'first');
    await service.submit(authorName: 'a', text: 'second');
    final posts = await service.watch().first;
    // Ordering (isOfficial desc, createdAt desc) is applied by Firestore; the
    // fake does not order booleans reliably, so only the content is asserted.
    expect(posts.map((p) => p.text).toSet(), {'first', 'second'});
    expect(posts.every((p) => p.authorId == 'u1'), isTrue);
  });

  test('blank author names fall back to ชาวนา', () async {
    final service = build();
    final post = await service.submit(authorName: '   ', text: 'hi');
    expect(post.authorName, 'ชาวนา');
    await service.addComment(post.id, authorName: '', text: 'yo');
    final c = (await doc(post.id))['comments'] as List<dynamic>;
    expect((c.single as Map<String, dynamic>)['authorName'], 'ชาวนา');
  });
}
