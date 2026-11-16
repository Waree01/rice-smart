import 'package:dart_geohash/dart_geohash.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rice_smart/core/utils/geo.dart';

void main() {
  test('haversine Bangkok -> Chiang Mai is ~580-600 km', () {
    final d = haversineKm(13.7563, 100.5018, 18.7883, 98.9853);
    expect(d, inInclusiveRange(580, 600));
  });

  test('haversine of identical points is zero', () {
    expect(haversineKm(14.0, 100.0, 14.0, 100.0), closeTo(0, 1e-9));
  });

  test('geohashNeighbors returns 8 distinct cells', () {
    final n = geohashNeighbors('w4rq');
    expect(n, hasLength(8));
    expect(n.toSet(), hasLength(8));
    expect(n, isNot(contains('w4rq')));
  });

  test('geohashCenter round-trips with encode (lat/lon order)', () {
    const lat = 14.07;
    const lon = 100.62;
    final hash = GeoHasher().encode(lon, lat, precision: 5);
    final c = geohashCenter(hash);
    expect(c.lat, closeTo(lat, 0.03));
    expect(c.lon, closeTo(lon, 0.03));
    expect(haversineKm(lat, lon, c.lat, c.lon), lessThan(4));
  });

  test('coverageGeohash4 at a cell centre with 5 km radius = 1 cell', () {
    final c = geohashCenter(GeoHasher().encode(100.62, 14.07, precision: 4));
    final cells = coverageGeohash4(c.lat, c.lon, 5);
    expect(cells, [GeoHasher().encode(c.lon, c.lat, precision: 4)]);
  });

  test('coverageGeohash4 1 km from an edge = 2 cells', () {
    final cell = GeoHasher().encode(100.62, 14.07, precision: 4);
    final c = geohashCenter(cell);
    // ~1 km inside the east edge (0.3515625/2 deg of lon = ~19.5 km half width).
    const kmPerLonDeg = 111.32 * 0.9698; // cos(14.07 deg)
    final lon = c.lon + 0.3515625 / 2 - 1 / kmPerLonDeg;
    final cells = coverageGeohash4(c.lat, lon, 3);
    expect(cells, hasLength(2));
    expect(cells.first, cell);
  });

  test('coverageGeohash4 1 km from a corner = 4 cells', () {
    final cell = GeoHasher().encode(100.62, 14.07, precision: 4);
    final c = geohashCenter(cell);
    final lat = c.lat + 0.17578125 / 2 - 0.3 / 111.0;
    final lon = c.lon + 0.3515625 / 2 - 0.3 / (111.32 * 0.9698);
    final cells = coverageGeohash4(lat, lon, 3);
    expect(cells, hasLength(4));
    expect(cells.toSet(), hasLength(4));
  });
}
