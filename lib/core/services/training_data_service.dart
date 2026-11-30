// ============================================================
// training_data_service.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: บริการจัดการ "ชุดข้อมูลสำหรับฝึกโมเดล" (training dataset) ที่แอดมินดูแล
// รองรับ CRUD ของตัวอย่าง (รูปภาพ + ป้ายกำกับคลาสโรค/ศัตรูข้าว) บน Firestore (training_samples)
// โดยรูปอยู่ใน Storage (training_images/{id}.jpg) รวมถึงสรุปจำนวนตัวอย่างต่อคลาส
// ใช้กับหน้าจอแอดมิน "จัดการชุดข้อมูลเทรน" (ตัวอย่างจากการติดป้ายในคิวตรวจจะถูกเพิ่มโดย Cloud Function)
// ============================================================
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:logger/logger.dart';
import 'package:uuid/uuid.dart';

import '../../models/community_report.dart' show ReportKind;
import '../../models/training_sample.dart';
import '../utils/image_compress.dart';
import 'image_store.dart';

/// Admin-owned store for the classifier's **training dataset**.
///
/// Backs the "จัดการชุดข้อมูลเทรน" admin screen: admins can add, edit,
/// and delete labelled (image, class) examples in Firestore; images live in
/// Storage under `training_images/`. Admin-only per the Firestore rules.
/// บริการข้อมูลฝึกโมเดลบน Firestore (เพิ่ม/แก้ไข/ลบ/นับตามคลาส)
class TrainingDataService {
  TrainingDataService({
    FirebaseFirestore? firestore,
    ImageStore? imageStore,
    Future<Uint8List> Function(String path)? compress,
    Logger? logger,
  })  : _firestoreOverride = firestore,
        _imageStore = imageStore,
        _compress = compress ?? compressForUpload,
        _logger = logger ?? Logger();

  final FirebaseFirestore? _firestoreOverride;
  final ImageStore? _imageStore;
  final Future<Uint8List> Function(String path) _compress;
  final Logger _logger;
  static const _uuid = Uuid();

  FirebaseFirestore get _db => _firestoreOverride ?? FirebaseFirestore.instance;
  ImageStore get _images => _imageStore ?? FirebaseImageStore();

  CollectionReference<Map<String, dynamic>> get _samples =>
      _db.collection('training_samples');

  /// Prefix of objects owned by this dataset (review images are shared with
  /// the review queue and must never be deleted from here).
  static const _ownImagePrefix = 'training_images/';

  /// Compress + upload [localPath] to `training_images/{id}.jpg`.
  /// Throws [StateError] when the upload fails so the admin is told.
  Future<String> _uploadImage(String id, String localPath) async {
    final bytes = await _compress(localPath);
    final path = await _images.upload('$_ownImagePrefix$id.jpg', bytes);
    if (path == null) throw StateError('Image upload failed');
    return path;
  }

  /// Every example, newest edit first.
  Stream<List<TrainingSample>> watchAll() =>
      _samples.orderBy('updatedAt', descending: true).snapshots().map(
            (s) => s.docs
                .map((d) => TrainingSample.fromFirestore(d.id, d.data()))
                .toList(),
          );

  /// Add a new labelled example (admin).
  /// [localImagePath] is uploaded to `training_images/{id}.jpg`.
  Future<TrainingSample> add({
    required ReportKind kind,
    required String labelId,
    String? localImagePath,
    String? note,
  }) async {
    final id = _uuid.v4();
    final imagePath =
        localImagePath == null ? null : await _uploadImage(id, localImagePath);
    await _samples.doc(id).set({
      'kind': kind.name,
      'labelId': labelId,
      'imagePath': imagePath,
      'note': note,
      'source': TrainingSource.manual.name,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _logger.i('Training sample added ($labelId)');
    final now = DateTime.now();
    return TrainingSample(
      id: id,
      kind: kind,
      labelId: labelId,
      imagePath: imagePath,
      note: note,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Edit label / note / image (a new [localImagePath] replaces the photo).
  /// Only the passed fields change; `updatedAt` always does.
  Future<void> update(
    String id, {
    ReportKind? kind,
    String? labelId,
    String? localImagePath,
    String? note,
  }) async {
    final imagePath =
        localImagePath == null ? null : await _uploadImage(id, localImagePath);
    await _samples.doc(id).update({
      if (kind != null) 'kind': kind.name,
      if (labelId != null) 'labelId': labelId,
      if (imagePath != null) 'imagePath': imagePath,
      if (note != null) 'note': note,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _logger.i('Training sample updated ($id)');
  }

  /// Remove an example; also deletes its own Storage image (best effort).
  Future<void> delete(String id) async {
    final ref = _samples.doc(id);
    final path = (await ref.get()).data()?['imagePath'] as String?;
    await ref.delete();
    if (path != null && path.startsWith(_ownImagePrefix)) {
      try {
        await _images.delete(path);
      } catch (e) {
        _logger.w('Training image delete failed ($path)', error: e);
      }
    }
    _logger.i('Training sample deleted ($id)');
  }

  /// How many examples exist per class id — powers the per-class balance
  /// summary so the admin can see which classes need more data.
  static Map<String, int> countsFrom(List<TrainingSample> samples) {
    final out = <String, int>{};
    for (final s in samples) {
      out[s.labelId] = (out[s.labelId] ?? 0) + 1;
    }
    return out;
  }
}
