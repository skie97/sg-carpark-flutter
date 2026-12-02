import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/domain/svy21.dart';

// Reference values computed with pyproj, EPSG:3414 → EPSG:4326.
void main() {
  const tolerance = 1e-6; // ~0.1 m

  test('should_return_projection_origin_for_false_easting_and_northing', () {
    final point = svy21ToWgs84(easting: 28001.642, northing: 38744.572);

    expect(point.latitude, closeTo(1.366666667, tolerance));
    expect(point.longitude, closeTo(103.833333333, tolerance));
  });

  test('should_convert_albert_centre_carpark_to_known_wgs84_point', () {
    final point = svy21ToWgs84(easting: 30314.7936, northing: 31490.4942);

    expect(point.latitude, closeTo(1.301063272, tolerance));
    expect(point.longitude, closeTo(103.854118050, tolerance));
  });

  test('should_convert_aljunied_crescent_carpark_to_known_wgs84_point', () {
    final point = svy21ToWgs84(easting: 33758.4143, northing: 33695.5198);

    expect(point.latitude, closeTo(1.321004290, tolerance));
    expect(point.longitude, closeTo(103.885060948, tolerance));
  });
}
