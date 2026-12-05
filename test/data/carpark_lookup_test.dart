import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/data/carpark_lookup.dart';
import 'package:hdb_carpark/data/data_mall_feed.dart';
import 'package:hdb_carpark/data/live_feed.dart';
import 'package:hdb_carpark/domain/data_mall_snapshot.dart';
import 'package:hdb_carpark/domain/live_snapshot.dart';
import 'package:hdb_carpark/domain/lots.dart';

import '../domain/carpark_fixtures.dart';

final _now = DateTime.utc(2026, 12, 5, 9);

LiveSnapshot _snapshot(DateTime at, Map<String, LotCount> car) => LiveSnapshot(
  takenAt: at,
  availability: {
    for (final MapEntry(key: id, value: count) in car.entries)
      id: LiveAvailability(carparkNumber: id, lots: {LotType.car: count}, updatedAt: at),
  },
);

void main() {
  final hdb = LiveFeed(
    current: _snapshot(_now, {'BE12': const LotCount(available: 30, total: 105)}),
    halfHourAgo: _snapshot(
      _now.subtract(const Duration(minutes: 30)),
      {'BE12': const LotCount(available: 50, total: 105)},
    ),
  );
  final suntec = dataMallCarpark('1');
  final latest = _snapshot(_now, {'LTA-1': const LotCount.freeOnly(100)});
  final dataMall = DataMallFeed(
    current: DataMallSnapshot(
      fetchedAt: _now,
      carparks: {suntec.id: suntec},
      live: latest,
    ),
  );
  final lots = LiveLots(hdb: hdb, dataMall: dataMall);

  test('should_find_live_lots_for_hdb_and_datamall_carparks', () {
    expect(lots.availabilityOf('BE12')!.car, const LotCount(available: 30, total: 105));
    expect(lots.availabilityOf('LTA-1')!.car, const LotCount.freeOnly(100));
    expect(lots.availabilityOf('NOPE'), isNull);
  });

  test('should_give_a_trend_for_hdb_carparks_only', () {
    expect(lots.carTrendOf('BE12')!.change, -20);
    expect(lots.carTrendOf('LTA-1'), isNull);
  });

  test('should_list_hdb_carparks_then_datamall_carparks', () {
    final be12 = carpark('BE12');

    final all = allCarparks(hdb: {be12.id: be12}, dataMall: dataMall);

    expect(all.keys, ['BE12', 'LTA-1']);
    expect(all['LTA-1'], suntec);
  });

  test('should_list_only_hdb_carparks_before_datamall_answers', () {
    final be12 = carpark('BE12');

    expect(allCarparks(hdb: {be12.id: be12}, dataMall: const DataMallFeed()).keys, ['BE12']);
  });
}
