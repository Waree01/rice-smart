// ============================================================
// community_reports_service.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: ส่ง "รายงานโรค/แมลงศัตรูข้าวจากชุมชน" ขึ้น Firestore (reports) หลังเกษตรกรสแกนใบข้าว
//   แปลงพิกัด GPS เป็น geohash5/geohash4 บนเครื่องก่อนส่ง (พิกัดจริงไม่ออกจากเครื่อง)
//   และอ่านกลุ่มการระบาด (clusters) ที่ Cloud Functions คำนวณไว้ สำหรับหน้าแอดมิน
// ============================================================

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dart_geohash/dart_geohash.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:logger/logger.dart';

import '../../models/community_report.dart';

/// Writes community reports and reads outbreak clusters (Firestore).
///
/// Report doc id is deterministic (`{uid}_{conditionId}_{utcDay}`, utcDay = integer
/// days since epoch in UTC) so a user can contribute one report per condition
/// per day. Reports are create-only: a same-day duplicate is rejected by the
/// rules (permission-denied) and treated as a normal skip.
/// Clusters are computed server-side; clients only read them (admin).
///
/// บริการรายงานชุมชน: ส่งรายงาน + อ่านกลุ่มการระบาด
class CommunityReportsService {
  CommunityReportsService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    Logger? logger,
  })  : _firestoreOverride = firestore,
        _authOverride = auth,
        _logger = logger ?? Logger();

  final FirebaseFirestore? _firestoreOverride;
  final FirebaseAuth? _authOverride;
  final Logger _logger;
  final _geo = GeoHasher();

  // Resolved lazily so constructing the service never requires Firebase.
  FirebaseFirestore get _db => _firestoreOverride ?? FirebaseFirestore.instance;
  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;

  /// Minimum model confidence for a detection to be shared.
  static const double minConfidence = 0.55;

  CollectionReference<Map<String, dynamic>> get _reports =>
      _db.collection('reports');
  CollectionReference<Map<String, dynamic>> get _clusters =>
      _db.collection('clusters');

  /// Record an observation. Returns the written report or null when
  /// skipped (healthy / low confidence / not signed in / write failure).
  /// Never throws into the diagnosis flow.
  Future<CommunityReport?> submit({
    required ReportKind kind,
    required String conditionId,
    required String conditionNameTh,
    required double confidence,
    required double lat,
    required double lon,
    String? provinceTh,
  }) async {
    try {
      if (conditionId == 'healthy' || confidence < minConfidence) return null;
      final uid = _auth.currentUser?.uid;
      if (uid == null) {
        _logger.w('Community report skipped: not signed in');
        return null;
      }
      // GeoHasher.encode takes longitude first.
      final g5 = _geo.encode(lon, lat, precision: 5);
      final g4 = g5.substring(0, 4);
      final now = DateTime.now();
      final utcDay = now.toUtc().millisecondsSinceEpoch ~/ 86400000;
      final id = '${uid}_${conditionId}_$utcDay';
      final report = CommunityReport(
        id: id,
        uid: uid,
        kind: kind,
        conditionId: conditionId,
        conditionNameTh: conditionNameTh,
        confidence: confidence,
        geohash5: g5,
        geohash4: g4,
        provinceTh: provinceTh,
        reportedAt: now,
      );
      await _reports.doc(id).set(report.toFirestore());
      _logger.i('Community report written ($conditionId @ $g5)');
      return report;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        // Create-only rule: a same-day duplicate is an expected skip.
        _logger.i('Community report skipped (already reported today)');
        return null;
      }
      _logger.w('Community report failed', error: e);
      return null;
    } catch (e, st) {
      _logger.w('Community report failed', error: e, stackTrace: st);
      return null;
    }
  }

  Query<Map<String, dynamic>> get _clusterQuery =>
      _clusters.orderBy('lastReport', descending: true);

  List<OutbreakCluster> _parse(QuerySnapshot<Map<String, dynamic>> s) =>
      s.docs.map((d) => OutbreakCluster.fromFirestore(d.id, d.data())).toList();

  /// Live clusters, newest first (admin only per Firestore rules).
  Stream<List<OutbreakCluster>> watchClusters() =>
      _clusterQuery.snapshots().map(_parse);

  /// One-shot read of clusters, newest first.
  Future<List<OutbreakCluster>> clusters() async =>
      _parse(await _clusterQuery.get());
}
