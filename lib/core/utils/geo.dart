// ============================================================
// geo.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: ฟังก์ชันช่วยด้านพิกัด/geohash ที่ใช้ร่วมกันในระบบเตือนการระบาด
//   คำนวณระยะทาง haversine, หา geohash เพื่อนบ้าน, หาจุดศูนย์กลางของเซลล์ geohash
//   และหาชุด geohash4 ที่ครอบคลุมรัศมีประกาศ (ใช้เป็น topic ของ FCM)
// ============================================================

import 'dart:math' as math;

import 'package:dart_geohash/dart_geohash.dart';

/// Mean Earth radius in kilometres (spherical model).
const double _earthRadiusKm = 6371.0088;

double _rad(double deg) => deg * math.pi / 180.0;

/// Great-circle distance in km between two WGS84 points (haversine).
/// ระยะทางตามผิวโลกเป็นกิโลเมตรระหว่างสองพิกัด
double haversineKm(double lat1, double lon1, double lat2, double lon2) {
  final dLat = _rad(lat2 - lat1);
  final dLon = _rad(lon2 - lon1);
  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(_rad(lat1)) *
          math.cos(_rad(lat2)) *
          math.pow(math.sin(dLon / 2), 2);
  return 2 * _earthRadiusKm * math.asin(math.min(1.0, math.sqrt(a)));
}

/// The 8 geohash cells surrounding [geohash] (same precision).
/// geohash เพื่อนบ้านทั้ง 8 ทิศ
List<String> geohashNeighbors(String geohash) => [
      for (final e in GeoHasher().neighbors(geohash).entries)
        if (e.key != Direction.CENTRAL.name) e.value,
    ];

/// Centre of a geohash cell.
///
/// NOTE: `GeoHasher.decode` returns `[longitude, latitude]` (lon first);
/// this helper swaps it into named fields so callers cannot mix them up.
/// จุดศูนย์กลางของเซลล์ geohash
({double lat, double lon}) geohashCenter(String geohash) {
  final p = GeoHasher().decode(geohash);
  return (lat: p[1], lon: p[0]);
}

/// geohash-4 cell size in degrees (20 bits: 10 lon, 10 lat).
const double _cell4LonDeg = 0.3515625;
const double _cell4LatDeg = 0.17578125;

/// geohash4 cells whose bounding box intersects the circle of [radiusKm]
/// around ([lat], [lon]). The centre cell is always first; a neighbour is
/// included only when the nearest point of its box (the alert centre clamped
/// to the box) lies within the radius. Only the 8 direct neighbours are
/// considered, which covers radii up to one cell (~19 km).
/// ชุด geohash4 ที่วงกลมรัศมีตัดกับเซลล์จริง (เซลล์ตัวเองเสมอ + เพื่อนบ้านที่ถูกตัด)
List<String> coverageGeohash4(double lat, double lon, double radiusKm) {
  final cell = GeoHasher().encode(lon, lat, precision: 4);
  final result = <String>[cell];
  for (final n in geohashNeighbors(cell)) {
    final c = geohashCenter(n);
    final nearestLat =
        lat.clamp(c.lat - _cell4LatDeg / 2, c.lat + _cell4LatDeg / 2);
    final nearestLon =
        lon.clamp(c.lon - _cell4LonDeg / 2, c.lon + _cell4LonDeg / 2);
    if (haversineKm(lat, lon, nearestLat.toDouble(), nearestLon.toDouble()) <=
        radiusKm) {
      result.add(n);
    }
  }
  return result;
}
