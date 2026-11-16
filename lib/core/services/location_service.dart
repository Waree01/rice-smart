// ============================================================
// location_service.dart
// ------------------------------------------------------------
// อ่านตำแหน่งปัจจุบันด้วย geolocator พร้อมจัดการกรณีปิด GPS / ไม่ให้สิทธิ์
// และตรวจว่าพิกัดอยู่ในประเทศไทยโดยประมาณ คืนผลเป็น [LocationResult]
// ============================================================

import 'package:geolocator/geolocator.dart';

/// Result of a GPS lookup: either coordinates or a Thai error message.
class LocationResult {
  const LocationResult.ok(double this.lat, double this.lon) : error = null;
  const LocationResult.failure(String this.error)
      : lat = null,
        lon = null;

  final double? lat;
  final double? lon;

  /// Thai, user-facing error message (null on success).
  final String? error;

  bool get isOk => error == null;
}

/// Thin wrapper over geolocator (injectable for tests via [positionProvider]).
class LocationService {
  LocationService({Future<Position> Function()? positionProvider})
      : _positionProvider = positionProvider;

  final Future<Position> Function()? _positionProvider;

  /// Rough Thailand bounding box.
  static bool inThailand(double lat, double lon) =>
      lat >= 5 && lat <= 21 && lon >= 97 && lon <= 106;

  /// Gets the current position with permission handling.
  Future<LocationResult> getCurrent() async {
    try {
      if (_positionProvider == null) {
        if (!await Geolocator.isLocationServiceEnabled()) {
          return const LocationResult.failure(
            'กรุณาเปิดบริการตำแหน่ง (GPS) ของเครื่อง',
          );
        }
        var perm = await Geolocator.checkPermission();
        if (perm == LocationPermission.denied) {
          perm = await Geolocator.requestPermission();
        }
        if (perm == LocationPermission.denied) {
          return const LocationResult.failure(
            'ไม่ได้รับอนุญาตให้เข้าถึงตำแหน่ง คุณเลือกจังหวัดเองได้',
          );
        }
        if (perm == LocationPermission.deniedForever) {
          return const LocationResult.failure(
            'การเข้าถึงตำแหน่งถูกปิดถาวร กรุณาเปิดในการตั้งค่าของเครื่อง',
          );
        }
      }
      final pos = await (_positionProvider?.call() ??
          Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
              timeLimit: Duration(seconds: 15),
            ),
          ));
      if (!inThailand(pos.latitude, pos.longitude)) {
        return const LocationResult.failure(
          'ตำแหน่งอยู่นอกประเทศไทย กรุณาเลือกจังหวัดแทน',
        );
      }
      return LocationResult.ok(pos.latitude, pos.longitude);
    } catch (_) {
      return const LocationResult.failure(
        'ไม่สามารถอ่านตำแหน่งได้ในขณะนี้ กรุณาลองใหม่',
      );
    }
  }
}
