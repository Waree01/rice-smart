// ============================================================
// image_store.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: ชั้นเก็บรูปภาพบน Firebase Storage (review_images/, training_images/, post_images/)
//   ImageStore เป็น interface เพื่อให้ service ทดสอบด้วย fake ได้ FirebaseImageStore เป็นตัวจริง
//   อัปโหลดแล้วคืน object path เมื่อสำเร็จ หรือ null เมื่อล้มเหลว (ไม่ throw เข้า flow สแกน)
// ============================================================

import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';

/// Abstract image storage keyed by Storage object path.
abstract class ImageStore {
  /// Upload JPEG [jpegBytes] to [objectPath]. Returns the path on success,
  /// null on failure (never throws).
  Future<String?> upload(String objectPath, Uint8List jpegBytes);

  /// Resolve a download URL for [objectPath].
  Future<String> downloadUrl(String objectPath);

  /// Delete the object at [objectPath] (best effort callers may ignore errors).
  Future<void> delete(String objectPath);
}

/// [ImageStore] backed by Firebase Storage (default bucket).
class FirebaseImageStore implements ImageStore {
  FirebaseImageStore({FirebaseStorage? storage, Logger? logger})
      : _storageOverride = storage,
        _logger = logger ?? Logger();

  final FirebaseStorage? _storageOverride;
  final Logger _logger;

  // Resolved lazily so constructing the store never requires Firebase.
  FirebaseStorage get _storage => _storageOverride ?? FirebaseStorage.instance;

  @override
  Future<String?> upload(String objectPath, Uint8List jpegBytes) async {
    try {
      await _storage.ref(objectPath).putData(
            jpegBytes,
            SettableMetadata(contentType: 'image/jpeg'),
          );
      return objectPath;
    } catch (e, st) {
      _logger.w('Image upload failed ($objectPath)', error: e, stackTrace: st);
      return null;
    }
  }

  @override
  Future<String> downloadUrl(String objectPath) =>
      _storage.ref(objectPath).getDownloadURL();

  @override
  Future<void> delete(String objectPath) => _storage.ref(objectPath).delete();
}

/// Shared image store for the whole app.
final imageStoreProvider = Provider<ImageStore>((ref) => FirebaseImageStore());
