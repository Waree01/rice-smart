// ============================================================
// models/community_report.dart
// ------------------------------------------------------------
// โมเดลรายงานโรค/ศัตรูพืชที่แชร์ให้ชุมชนแบบไม่ระบุพิกัดจริง (CommunityReport)
// และกลุ่มรายงานที่บ่งชี้การระบาด (OutbreakCluster) ซึ่งสร้างโดย Cloud Functions
// เก็บบน Firestore: reports/{uid}_{conditionId}_{utcDay} และ clusters/{geohash5}_{conditionId}
// ============================================================

import 'package:cloud_firestore/cloud_firestore.dart';

/// Read a Firestore timestamp tolerantly (Timestamp, DateTime, ISO string
/// or epoch millis); falls back to [fallback] / now when missing.
/// อ่านเวลาจาก Firestore อย่างยืดหยุ่น
DateTime parseFirestoreTime(Object? v, {DateTime? fallback}) {
  if (v is Timestamp) return v.toDate();
  if (v is DateTime) return v;
  if (v is String) return DateTime.tryParse(v) ?? (fallback ?? DateTime.now());
  if (v is num) return DateTime.fromMillisecondsSinceEpoch(v.toInt());
  return fallback ?? DateTime.now();
}

/// A single disease/pest observation shared with the community.
///
/// Privacy: only the condition class + geohash-5 (~4.9 km cell) + the
/// reporter uid (needed for per-user dedup) are stored. No image bytes
/// and no exact coordinates leave the device.
///
/// (ภาษาไทย) รายงานการพบโรค/ศัตรูพืชหนึ่งครั้ง — ไม่เก็บพิกัดจริง
class CommunityReport {
  /// Document id: `{uid}_{conditionId}_{utcDay}`.
  final String id;
  final String uid;
  final ReportKind kind;

  /// KB id of the condition (e.g. `rice_blast`, `brown_planthopper`).
  final String conditionId;

  /// Localized display name at report time.
  final String conditionNameTh;

  /// Model confidence 0..1.
  final double confidence;

  /// Geohash at precision 5 (~4.9 km x 4.9 km).
  final String geohash5;

  /// Geohash at precision 4 (prefix of [geohash5]) for FCM topic routing.
  final String geohash4;

  /// Optional human-readable province for UI display.
  final String? provinceTh;

  final DateTime reportedAt;

  const CommunityReport({
    required this.id,
    required this.uid,
    required this.kind,
    required this.conditionId,
    required this.conditionNameTh,
    required this.confidence,
    required this.geohash5,
    required this.geohash4,
    required this.reportedAt,
    this.provinceTh,
  });

  /// Firestore map. `reportedAt` is always a server timestamp on write.
  Map<String, dynamic> toFirestore() => {
        'uid': uid,
        'kind': kind.name,
        'conditionId': conditionId,
        'conditionNameTh': conditionNameTh,
        'confidence': confidence,
        'geohash5': geohash5,
        'geohash4': geohash4,
        'provinceTh': provinceTh,
        'reportedAt': FieldValue.serverTimestamp(),
      };

  /// Parse a Firestore document (tolerant of missing/legacy fields).
  factory CommunityReport.fromFirestore(
    String id,
    Map<String, dynamic> data,
  ) {
    final g5 = (data['geohash5'] as String?) ?? '';
    return CommunityReport(
      id: id,
      uid: (data['uid'] as String?) ?? '',
      kind: ReportKind.values.firstWhere(
        (k) => k.name == data['kind'],
        orElse: () => ReportKind.disease,
      ),
      conditionId: (data['conditionId'] as String?) ?? '',
      conditionNameTh: (data['conditionNameTh'] as String?) ?? '',
      confidence: (data['confidence'] as num?)?.toDouble() ?? 0,
      geohash5: g5,
      geohash4: (data['geohash4'] as String?) ??
          (g5.length >= 4 ? g5.substring(0, 4) : g5),
      provinceTh: data['provinceTh'] as String?,
      reportedAt: parseFirestoreTime(data['reportedAt']),
    );
  }
}

/// ประเภทของรายงาน: โรค หรือ ศัตรูพืช (ใช้ร่วมกับโมเดลอื่นหลายตัว)
enum ReportKind { disease, pest }

/// ระดับของ cluster: เฝ้าระวัง (2 ราย) หรือ ระบาด (>= 3 ราย)
enum ClusterLevel { watch, hot }

/// A cluster of reports that indicates a potential outbreak. Written only
/// by Cloud Functions (`clusters/{geohash5}_{conditionId}`); read-only here.
class OutbreakCluster {
  final String id;
  final String conditionId;
  final String conditionNameTh;
  final ReportKind kind;
  final String geohash5;
  final double centerLat;
  final double centerLng;

  /// Distinct reporters inside this cell (14-day window).
  final int cellCount;

  /// Distinct reporters in this cell + 8 neighbours (14-day window).
  final int reportCount;
  final ClusterLevel level;

  /// Set once an alert has been broadcast for this cluster.
  final String? alertId;
  final DateTime firstReport;
  final DateTime lastReport;
  final String? provinceTh;

  const OutbreakCluster({
    required this.id,
    required this.conditionId,
    required this.conditionNameTh,
    required this.kind,
    required this.geohash5,
    required this.centerLat,
    required this.centerLng,
    required this.cellCount,
    required this.reportCount,
    required this.level,
    required this.firstReport,
    required this.lastReport,
    this.alertId,
    this.provinceTh,
  });

  /// "ระบาดหนัก" = level hot (reportCount >= 3)
  bool get isHot => level == ClusterLevel.hot;

  /// Days between first and last report.
  int get windowDays => lastReport.difference(firstReport).inDays;

  /// Parse a Firestore document (tolerant of Timestamp/DateTime/string).
  factory OutbreakCluster.fromFirestore(String id, Map<String, dynamic> data) {
    final last = parseFirestoreTime(data['lastReport']);
    return OutbreakCluster(
      id: id,
      conditionId: (data['conditionId'] as String?) ?? '',
      conditionNameTh: (data['conditionNameTh'] as String?) ?? '',
      kind: ReportKind.values.firstWhere(
        (k) => k.name == data['kind'],
        orElse: () => ReportKind.disease,
      ),
      geohash5: (data['geohash5'] as String?) ?? '',
      centerLat: (data['centerLat'] as num?)?.toDouble() ?? 0,
      centerLng: (data['centerLng'] as num?)?.toDouble() ?? 0,
      cellCount: (data['cellCount'] as num?)?.toInt() ?? 0,
      reportCount: (data['reportCount'] as num?)?.toInt() ?? 0,
      level: data['level'] == 'hot' ? ClusterLevel.hot : ClusterLevel.watch,
      alertId: data['alertId'] as String?,
      firstReport: parseFirestoreTime(data['firstReport'], fallback: last),
      lastReport: last,
      provinceTh: data['provinceTh'] as String?,
    );
  }
}
