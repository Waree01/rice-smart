// ============================================================
// alert_service.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: บริการ "ประกาศเตือนการระบาด" บน Firestore (alerts) ที่แอดมินกระจายให้เกษตรกร
//   แอดมินเรียก broadcast() (Cloud Function ส่ง FCM ตาม targetGeohash4)
//   เกษตรกรอ่านรายการที่ใช้งานอยู่และกรองตามตำแหน่ง/จังหวัด
//   สถานะอ่าน/ยังไม่อ่านเก็บในเครื่องด้วย SharedPreferences
// ============================================================

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/community_report.dart';
import '../../models/outbreak_alert.dart';
import '../utils/geo.dart';

/// Outbreak alerts: admin broadcast + farmer-side filtered reads.
///
/// บริการประกาศเตือนการระบาด
class AlertService {
  AlertService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    Logger? logger,
  })  : _firestoreOverride = firestore,
        _authOverride = auth,
        _logger = logger ?? Logger();

  final FirebaseFirestore? _firestoreOverride;
  final FirebaseAuth? _authOverride;
  final Logger _logger;

  FirebaseFirestore get _db => _firestoreOverride ?? FirebaseFirestore.instance;
  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;

  /// Key holding ids of alerts the farmer already opened.
  static const _readKey = 'outbreak_alerts_read_v1';

  /// How long an alert stays valid after broadcast.
  static const alertLifetime = Duration(days: 14);

  CollectionReference<Map<String, dynamic>> get _alerts =>
      _db.collection('alerts');

  /// Publish an alert for [cluster] (admin action). Returns the new alert.
  Future<OutbreakAlert> broadcast({
    required OutbreakCluster cluster,
    required String areaLabel,
    required String message,
    double radiusKm = 5,
  }) async {
    final now = DateTime.now();
    final draft = OutbreakAlert(
      id: '',
      conditionId: cluster.conditionId,
      conditionNameTh: cluster.conditionNameTh,
      kind: cluster.kind,
      areaLabel: areaLabel,
      provinceTh: cluster.provinceTh,
      geohash5: cluster.geohash5,
      centerLat: cluster.centerLat,
      centerLng: cluster.centerLng,
      radiusKm: radiusKm,
      targetGeohash4: coverageGeohash4(
        cluster.centerLat,
        cluster.centerLng,
        radiusKm,
      ),
      pointCount: cluster.reportCount,
      message: message,
      broadcastAt: now,
      expiresAt: now.add(alertLifetime),
      createdBy: _auth.currentUser?.uid ?? '',
    );
    final ref = await _alerts.add(draft.toFirestore());
    _logger.i('Outbreak alert broadcast (${cluster.conditionId})');
    return OutbreakAlert.fromFirestore(ref.id, {
      ...draft.toFirestore(),
      'broadcastAt': Timestamp.fromDate(now),
    });
  }

  List<OutbreakAlert> _activeFrom(QuerySnapshot<Map<String, dynamic>> s) {
    final now = DateTime.now();
    final out = s.docs
        .map((d) => OutbreakAlert.fromFirestore(d.id, d.data()))
        .where((a) => a.active && a.expiresAt.isAfter(now))
        .toList()
      ..sort((a, b) => b.broadcastAt.compareTo(a.broadcastAt));
    return out;
  }

  Query<Map<String, dynamic>> get _activeQuery =>
      _alerts.where('active', isEqualTo: true);

  /// Active, unexpired alerts, newest first. `expiresAt` is filtered
  /// client-side to avoid needing a composite index.
  Future<List<OutbreakAlert>> active() async =>
      _activeFrom(await _activeQuery.get());

  /// Live variant of [active].
  Stream<List<OutbreakAlert>> watchActive() =>
      _activeQuery.snapshots().map(_activeFrom);

  /// Pure filter: keep alerts relevant to a farmer. With coordinates,
  /// keep those whose centre is within radiusKm + 1 km; otherwise fall
  /// back to a province match.
  static List<OutbreakAlert> filterFor(
    List<OutbreakAlert> alerts, {
    double? lat,
    double? lon,
    String? provinceTh,
  }) {
    if (lat != null && lon != null) {
      return alerts
          .where(
            (a) =>
                haversineKm(lat, lon, a.centerLat, a.centerLng) <=
                a.radiusKm + 1,
          )
          .toList();
    }
    if (provinceTh == null || provinceTh.isEmpty) return const [];
    return alerts.where((a) => a.provinceTh == provinceTh).toList();
  }

  /// Active alerts relevant to this farmer's location/province.
  Future<List<OutbreakAlert>> activeFor({
    double? lat,
    double? lon,
    String? provinceTh,
  }) async =>
      filterFor(await active(), lat: lat, lon: lon, provinceTh: provinceTh);

  /// Close a case (stops showing it to farmers).
  Future<void> dismiss(String id) => _alerts.doc(id).update({'active': false});

  /// Whether an active alert already exists for this condition + cell.
  Future<bool> hasActiveFor(String conditionId, String geohash5) async {
    final list = await active();
    return list
        .any((a) => a.conditionId == conditionId && a.geohash5 == geohash5);
  }

  // ── Read / unread tracking (local only) ───────────────────────────────

  /// Ids of alerts the farmer has already seen.
  Future<Set<String>> readIds() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_readKey) ?? const <String>[]).toSet();
  }

  /// How many of [alerts] the farmer hasn't opened yet (bell badge).
  Future<int> unreadCount(List<OutbreakAlert> alerts) async {
    final read = await readIds();
    return alerts.where((a) => !read.contains(a.id)).length;
  }

  /// Mark all [alerts] as read (clears the bell badge).
  Future<void> markAllRead(List<OutbreakAlert> alerts) async {
    final read = await readIds();
    read.addAll(alerts.map((a) => a.id));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_readKey, read.toList());
  }
}
