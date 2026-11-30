// ============================================================
// review_queue_service.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: จัดการ "คิวตรวจทาน" (active learning) สำหรับภาพที่โมเดลตรวจจับโรค/ศัตรูข้าว
// มั่นใจต่ำ เก็บใน Firestore (review_samples) และรูปใน Storage (review_images/{uid}/{id}.jpg)
// เกษตรกรเป็นคนสร้างเอกสาร แอดมินอ่าน/ติดป้าย/ข้าม และคำนวณสถิติความแม่นยำของโมเดลสำหรับแดชบอร์ด
// ข้อมูลที่ติดป้ายแล้ว Cloud Function จะคัดลอกเป็นข้อมูลฝึกโมเดล (training_samples) ให้อัตโนมัติ
// ============================================================
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:logger/logger.dart';
import 'package:uuid/uuid.dart';

import '../../models/community_report.dart' show ReportKind;
import '../../models/review_sample.dart';
import '../utils/image_compress.dart';
import 'image_store.dart';

/// Active-learning queue for low-confidence detections (Firestore + Storage).
///
/// Farmers' phones create samples; admins read, label or skip them (enforced
/// by the Firestore rules). Methods that run in the scan flow never throw.
/// บริการคิวตรวจทานตัวอย่างที่โมเดลไม่แน่ใจ
class ReviewQueueService {
  ReviewQueueService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    ImageStore? imageStore,
    Future<Uint8List> Function(String path)? compress,
    Logger? logger,
  })  : _firestoreOverride = firestore,
        _authOverride = auth,
        _imageStore = imageStore,
        _compress = compress ?? compressForUpload,
        _logger = logger ?? Logger();

  final FirebaseFirestore? _firestoreOverride;
  final FirebaseAuth? _authOverride;
  final ImageStore? _imageStore;
  final Future<Uint8List> Function(String path) _compress;
  final Logger _logger;

  /// ตัวสร้างรหัสสุ่ม (UUID v4) ให้แต่ละตัวอย่าง
  static const _uuid = Uuid();

  // Resolved lazily so constructing the service never requires Firebase.
  FirebaseFirestore get _db => _firestoreOverride ?? FirebaseFirestore.instance;
  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;
  ImageStore get _images => _imageStore ?? FirebaseImageStore();

  CollectionReference<Map<String, dynamic>> get _samples =>
      _db.collection('review_samples');

  /// Add a sample the classifier was unsure about, to be reviewed later.
  /// Compresses + uploads [localImagePath] first (imagePath stays null if
  /// that fails). Returns null when not signed in or the write fails;
  /// never throws into the diagnosis flow.
  Future<ReviewSample?> enqueue({
    required ReportKind kind,
    required String aiGuessId,
    required String aiGuessTh,
    required double confidence,
    String? localImagePath,
  }) async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid == null) {
        _logger.w('Review sample skipped: not signed in');
        return null;
      }
      final id = _uuid.v4();
      String? imagePath;
      if (localImagePath != null) {
        try {
          final bytes = await _compress(localImagePath);
          imagePath = await _images.upload('review_images/$uid/$id.jpg', bytes);
        } catch (e) {
          _logger.w(
            'Review image prepare failed; saving without photo',
            error: e,
          );
        }
      }
      final sample = ReviewSample(
        id: id,
        uid: uid,
        kind: kind,
        imagePath: imagePath,
        aiGuessId: aiGuessId,
        aiGuessTh:
            aiGuessTh.length > 60 ? aiGuessTh.substring(0, 60) : aiGuessTh,
        confidence: confidence,
        createdAt: DateTime.now(),
      );
      await _samples.doc(id).set(sample.toFirestore());
      _logger.i(
        'Review sample queued ($aiGuessId @ ${(confidence * 100).round()}%)',
      );
      return sample;
    } catch (e, st) {
      _logger.w('Review sample enqueue failed', error: e, stackTrace: st);
      return null;
    }
  }

  List<ReviewSample> _parse(QuerySnapshot<Map<String, dynamic>> s) =>
      s.docs.map((d) => ReviewSample.fromFirestore(d.id, d.data())).toList();

  /// Samples still awaiting review, oldest first (FIFO labelling order).
  /// (admin only per Firestore rules)
  Stream<List<ReviewSample>> watchPending() => _samples
      .where('status', isEqualTo: ReviewStatus.pending.name)
      .orderBy('createdAt')
      .snapshots()
      .map(_parse);

  /// Latest 500 samples of any status, newest first (stats + dashboard).
  Stream<List<ReviewSample>> watchAll() => _samples
      .orderBy('createdAt', descending: true)
      .limit(500)
      .snapshots()
      .map(_parse);

  /// Confirm/correct a sample's label, marking it reviewed (admin action).
  /// Writes exactly status/correctedLabelId/reviewedAt/reviewedBy.
  Future<void> label(String id, String correctedLabelId) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    await _samples.doc(id).update({
      'status': ReviewStatus.labeled.name,
      'correctedLabelId': correctedLabelId,
      'reviewedAt': FieldValue.serverTimestamp(),
      'reviewedBy': uid,
    });
  }

  /// Skip a sample (e.g. unclear image) without producing a label.
  Future<void> skip(String id) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    await _samples.doc(id).update({
      'status': ReviewStatus.skipped.name,
      'reviewedAt': FieldValue.serverTimestamp(),
      'reviewedBy': uid,
    });
  }

  /// Aggregate counts for the admin dashboard.
  /// (modelAccuracy = สัดส่วนที่คนเห็นตรงกับ AI จากตัวอย่างที่ติดป้ายแล้ว)
  static ReviewStats statsFrom(List<ReviewSample> all, {DateTime? now}) {
    final today = now ?? DateTime.now();
    final pending = all.where((s) => s.status == ReviewStatus.pending).length;
    // นับตัวอย่างที่ติดป้ายเมื่อวันนี้
    final labeledToday = all.where((s) {
      final at = s.reviewedAt;
      return s.status == ReviewStatus.labeled &&
          at != null &&
          at.year == today.year &&
          at.month == today.month &&
          at.day == today.day;
    }).length;
    final labeled = all.where((s) => s.status == ReviewStatus.labeled).toList();
    // ความแม่นยำ = จำนวนที่คนไม่ต้องแก้ ÷ จำนวนที่ติดป้ายแล้ว
    final agree = labeled.where((s) => !s.wasCorrection).length;
    final accuracy = labeled.isEmpty ? null : agree / labeled.length;
    return ReviewStats(
      pending: pending,
      labeledToday: labeledToday,
      totalLabeled: labeled.length,
      modelAccuracy: accuracy,
    );
  }
}

/// Snapshot of queue counts shown on the admin dashboard.
/// สรุปตัวเลขของคิว (ค้างตรวจ ติดป้ายวันนี้ ติดป้ายทั้งหมด ความแม่นยำโมเดล)
class ReviewStats {
  /// จำนวนตัวอย่างที่ยังรอตรวจ
  final int pending;

  /// จำนวนที่ติดป้ายเสร็จในวันนี้
  final int labeledToday;

  /// จำนวนที่ติดป้ายเสร็จทั้งหมด
  final int totalLabeled;

  /// Fraction of reviewed samples where the model already agreed with
  /// the human (0..1), or null if nothing has been labelled yet.
  final double? modelAccuracy;

  const ReviewStats({
    required this.pending,
    required this.labeledToday,
    required this.totalLabeled,
    this.modelAccuracy,
  });
}
