// ============================================================
// models/outbreak_alert.dart
// ------------------------------------------------------------
// โมเดลประกาศเตือนการระบาด (OutbreakAlert) ที่แอดมินยืนยันและกระจายให้เกษตรกรในพื้นที่
// เก็บบน Firestore คอลเลกชัน alerts และแสดงเป็นแบนเนอร์แดงบนแดชบอร์ด/หน้าแจ้งเตือน
// ============================================================

import 'package:cloud_firestore/cloud_firestore.dart';

import 'community_report.dart';

/// An outbreak warning an admin has broadcast to farmers in an area.
///
/// Stored in `alerts/{autoId}`; the Cloud Function `onAlertCreated` pushes
/// an FCM message to each topic in [targetGeohash4].
///
/// (ภาษาไทย) ประกาศเตือนหนึ่งรายการ: โรค/ศัตรูพืช พื้นที่ รัศมี จุดศูนย์กลาง ข้อความ และสถานะ
class OutbreakAlert {
  final String id;
  final String conditionId;
  final String conditionNameTh;
  final ReportKind kind;

  /// Human-readable affected area, e.g. "อ.คลองหลวง ปทุมธานี".
  final String areaLabel;
  final String? provinceTh;

  /// Cluster cell this alert was raised from.
  final String geohash5;
  final double centerLat;
  final double centerLng;
  final double radiusKm;

  /// geohash4 cells (centre + 8 neighbours) whose FCM topics get the push.
  final List<String> targetGeohash4;
  final int pointCount;

  /// Message shown to farmers (Thai).
  final String message;

  final DateTime broadcastAt;
  final DateTime expiresAt;
  final bool active;
  final String createdBy;

  const OutbreakAlert({
    required this.id,
    required this.conditionId,
    required this.conditionNameTh,
    required this.kind,
    required this.areaLabel,
    required this.geohash5,
    required this.centerLat,
    required this.centerLng,
    required this.radiusKm,
    required this.targetGeohash4,
    required this.pointCount,
    required this.message,
    required this.broadcastAt,
    required this.expiresAt,
    this.createdBy = '',
    this.provinceTh,
    this.active = true,
  });

  /// Firestore map for creation. [broadcastAt] is a server timestamp and
  /// [expiresAt] is computed client-side (broadcast time + 14 days).
  Map<String, dynamic> toFirestore() => {
        'conditionId': conditionId,
        'conditionNameTh': conditionNameTh,
        'kind': kind.name,
        'areaLabel': areaLabel,
        'provinceTh': provinceTh,
        'geohash5': geohash5,
        'centerLat': centerLat,
        'centerLng': centerLng,
        'radiusKm': radiusKm,
        'targetGeohash4': targetGeohash4,
        'pointCount': pointCount,
        'message': message,
        'broadcastAt': FieldValue.serverTimestamp(),
        'expiresAt': Timestamp.fromDate(expiresAt),
        'active': active,
        'createdBy': createdBy,
      };

  /// Parse a Firestore document (tolerant of Timestamp/DateTime and
  /// of a pending server timestamp, which reads back as null).
  factory OutbreakAlert.fromFirestore(String id, Map<String, dynamic> data) {
    final broadcastAt = parseFirestoreTime(data['broadcastAt']);
    return OutbreakAlert(
      id: id,
      conditionId: (data['conditionId'] as String?) ?? '',
      conditionNameTh: (data['conditionNameTh'] as String?) ?? '',
      kind: ReportKind.values.firstWhere(
        (k) => k.name == data['kind'],
        orElse: () => ReportKind.disease,
      ),
      areaLabel: (data['areaLabel'] as String?) ?? '',
      provinceTh: data['provinceTh'] as String?,
      geohash5: (data['geohash5'] as String?) ?? '',
      centerLat: (data['centerLat'] as num?)?.toDouble() ?? 0,
      centerLng: (data['centerLng'] as num?)?.toDouble() ?? 0,
      radiusKm: (data['radiusKm'] as num?)?.toDouble() ?? 5,
      targetGeohash4:
          (data['targetGeohash4'] as List?)?.cast<String>() ?? const [],
      pointCount: (data['pointCount'] as num?)?.toInt() ?? 0,
      message: (data['message'] as String?) ?? '',
      broadcastAt: broadcastAt,
      expiresAt: parseFirestoreTime(
        data['expiresAt'],
        fallback: broadcastAt.add(const Duration(days: 14)),
      ),
      active: data['active'] as bool? ?? true,
      createdBy: (data['createdBy'] as String?) ?? '',
    );
  }
}
