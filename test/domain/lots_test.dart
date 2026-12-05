import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/domain/lots.dart';

void main() {
  test('should_be_plenty_when_free_ratio_at_least_fifteen_percent', () {
    expect(
      AvailabilityLevel.of(const LotCount(available: 15, total: 100)),
      AvailabilityLevel.plenty,
    );
  });

  test('should_be_low_when_free_ratio_below_fifteen_percent', () {
    expect(
      AvailabilityLevel.of(const LotCount(available: 14, total: 100)),
      AvailabilityLevel.low,
    );
  });

  test('should_be_full_when_no_lots_available', () {
    expect(
      AvailabilityLevel.of(const LotCount(available: 0, total: 100)),
      AvailabilityLevel.full,
    );
  });

  test('should_be_unknown_when_count_missing_or_total_zero', () {
    expect(AvailabilityLevel.of(null), AvailabilityLevel.unknown);
    expect(
      AvailabilityLevel.of(const LotCount(available: 0, total: 0)),
      AvailabilityLevel.unknown,
    );
  });

  test('should_clamp_free_ratio_when_available_exceeds_total', () {
    // Seen live: A88 motorcycle lots 64 available of 46.
    expect(const LotCount(available: 64, total: 46).freeRatio, 1.0);
    expect(const LotCount(available: -2, total: 46).freeRatio, 0.0);
  });

  test('should_map_lot_type_codes', () {
    expect(LotType.fromCode('C'), LotType.car);
    expect(LotType.fromCode('Y'), LotType.motorcycle);
    expect(LotType.fromCode('H'), LotType.heavyVehicle);
    expect(LotType.fromCode('S'), isNull);
  });

  group('without a total (DataMall gives free lots only)', () {
    test('should_be_plenty_at_thirty_or_more_free_lots', () {
      expect(AvailabilityLevel.of(const LotCount.freeOnly(30)), AvailabilityLevel.plenty);
    });

    test('should_be_low_from_one_to_twenty_nine_free_lots', () {
      expect(AvailabilityLevel.of(const LotCount.freeOnly(29)), AvailabilityLevel.low);
      expect(AvailabilityLevel.of(const LotCount.freeOnly(1)), AvailabilityLevel.low);
    });

    test('should_be_full_at_zero_free_lots', () {
      expect(AvailabilityLevel.of(const LotCount.freeOnly(0)), AvailabilityLevel.full);
    });

    test('should_have_no_free_ratio', () {
      expect(const LotCount.freeOnly(12).total, isNull);
      expect(const LotCount.freeOnly(12).freeRatio, isNull);
    });
  });
}
