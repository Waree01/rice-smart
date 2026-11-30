// ============================================================
// in_memory_image_store.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: ImageStore จำลองที่เก็บรูปไว้ในหน่วยความจำ ใช้ใน unit test แทน Firebase Storage
// ============================================================

import 'dart:typed_data';

import 'package:rice_smart/core/services/image_store.dart';

/// Fake [ImageStore] keeping uploaded bytes in a map.
class InMemoryImageStore implements ImageStore {
  /// Objects by path.
  final Map<String, Uint8List> objects = {};

  /// When true, [upload] fails by returning null.
  bool failUploads = false;

  @override
  Future<String?> upload(String objectPath, Uint8List jpegBytes) async {
    if (failUploads) return null;
    objects[objectPath] = jpegBytes;
    return objectPath;
  }

  @override
  Future<String> downloadUrl(String objectPath) async =>
      'https://example.test/$objectPath';

  @override
  Future<void> delete(String objectPath) async {
    objects.remove(objectPath);
  }
}
