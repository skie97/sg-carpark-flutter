import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/core/formatting.dart';

void main() {
  test('should_format_clock_time_in_singapore_time', () {
    expect(formatSingaporeClock(DateTime.utc(2026, 12, 2, 14, 5)), '22:05');
    expect(formatSingaporeClock(DateTime.utc(2026, 12, 2, 16, 30)), '00:30');
  });

  test('should_format_short_distances_in_metres_rounded_to_ten', () {
    expect(formatDistance(4), '10 m');
    expect(formatDistance(346), '350 m');
  });

  test('should_format_distances_from_one_kilometre_in_kilometres', () {
    expect(formatDistance(999.9), '1.0 km');
    expect(formatDistance(1260), '1.3 km');
    expect(formatDistance(12600), '13 km');
  });

  test('should_format_lot_change_with_sign', () {
    expect(formatLotChange(12), '+12');
    expect(formatLotChange(-8), '−8');
    expect(formatLotChange(0), '0');
  });
}
