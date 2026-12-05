import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/domain/live_snapshot.dart';
import 'package:hdb_carpark/domain/lots.dart';
import 'package:hdb_carpark/features/find_map/find_filters.dart';

import '../domain/carpark_fixtures.dart';

LiveAvailability _live(Map<LotType, LotCount> lots) => LiveAvailability(
  carparkNumber: 'A1',
  lots: lots,
  updatedAt: DateTime.utc(2026),
);

void main() {
  final info = carpark('A1'); // fixture: free parking NO, night parking YES
  final carOnly = _live({LotType.car: const LotCount(available: 5, total: 10)});
  final carFull = _live({LotType.car: const LotCount(available: 0, total: 10)});

  test('should_match_everything_with_default_filters', () {
    expect(const FindFilters().matches(info, carFull), isTrue);
    expect(const FindFilters().matches(info, null), isTrue);
  });

  test('should_count_car_lots_by_default', () {
    expect(const FindFilters().countFor(carOnly), carOnly.car);
  });

  test('should_count_motorcycle_lots_when_motorcycle_selected', () {
    const filters = FindFilters(lotType: LotType.motorcycle);
    final both = _live({
      LotType.car: const LotCount(available: 5, total: 10),
      LotType.motorcycle: const LotCount(available: 2, total: 4),
    });

    expect(filters.countFor(both), const LotCount(available: 2, total: 4));
  });

  test('should_hide_carparks_without_selected_lot_type', () {
    const filters = FindFilters(lotType: LotType.motorcycle);

    expect(filters.matches(info, carOnly), isFalse);
  });

  test('should_hide_full_and_unknown_when_available_only', () {
    const filters = FindFilters(availableOnly: true);

    expect(filters.matches(info, carOnly), isTrue);
    expect(filters.matches(info, carFull), isFalse);
    expect(filters.matches(info, null), isFalse);
  });

  test('should_filter_on_free_and_night_parking', () {
    expect(const FindFilters(freeParking: true).matches(info, carOnly), isFalse);
    expect(const FindFilters(nightParking: true).matches(info, carOnly), isTrue);
  });

  test('should_hide_datamall_carparks_when_filtering_on_free_or_night_parking', () {
    // DataMall says nothing about free or night parking.
    final mall = dataMallCarpark('1');
    final mallLive = _live({LotType.car: const LotCount.freeOnly(50)});

    expect(const FindFilters().matches(mall, mallLive), isTrue);
    expect(const FindFilters(freeParking: true).matches(mall, mallLive), isFalse);
    expect(const FindFilters(nightParking: true).matches(mall, mallLive), isFalse);
  });
}
