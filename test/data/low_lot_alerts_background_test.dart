import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/data/data_mall_availability_source.dart';
import 'package:hdb_carpark/data/live_availability_source.dart';
import 'package:hdb_carpark/data/low_lot_alerts_background.dart';
import 'package:hdb_carpark/domain/data_mall_snapshot.dart';
import 'package:hdb_carpark/domain/live_snapshot.dart';
import 'package:hdb_carpark/domain/lots.dart';

final _now = DateTime.utc(2026, 12, 5, 9);

LiveSnapshot _snapshot(Map<String, LotCount> car) => LiveSnapshot(
  takenAt: _now,
  availability: {
    for (final MapEntry(key: id, value: count) in car.entries)
      id: LiveAvailability(carparkNumber: id, lots: {LotType.car: count}, updatedAt: _now),
  },
);

class _HdbSource implements LiveAvailabilitySource {
  int calls = 0;

  @override
  Future<LiveSnapshot> fetch({DateTime? at}) async {
    calls++;
    return _snapshot({'BE12': const LotCount(available: 30, total: 105)});
  }
}

class _DataMallSource implements DataMallAvailabilitySource {
  int calls = 0;
  bool fail = false;

  @override
  Future<DataMallSnapshot> fetch() async {
    calls++;
    if (fail) throw const LiveFetchFailure(LiveFetchFailureKind.network);
    return DataMallSnapshot(
      fetchedAt: _now,
      carparks: const {},
      live: _snapshot({'LTA-1': const LotCount.freeOnly(12)}),
    );
  }
}

void main() {
  late _HdbSource hdb;
  late _DataMallSource dataMall;

  setUp(() {
    hdb = _HdbSource();
    dataMall = _DataMallSource();
  });

  test('should_read_free_car_lots_from_both_sources', () async {
    final free = await freeCarLotsOf(
      ['BE12', 'LTA-1'],
      source: hdb,
      dataMallSource: dataMall,
    );

    expect(free, {'BE12': 30, 'LTA-1': 12});
  });

  test('should_ask_only_the_source_a_watched_carpark_comes_from', () async {
    await freeCarLotsOf(['LTA-1'], source: hdb, dataMallSource: dataMall);
    expect(hdb.calls, 0);

    await freeCarLotsOf(['BE12'], source: hdb, dataMallSource: dataMall);
    expect(dataMall.calls, 1);
  });

  test('should_still_check_hdb_carparks_when_the_proxy_fails_or_is_not_set', () async {
    dataMall.fail = true;

    expect(
      await freeCarLotsOf(['BE12', 'LTA-1'], source: hdb, dataMallSource: dataMall),
      {'BE12': 30},
    );
    expect(
      await freeCarLotsOf(['BE12', 'LTA-1'], source: hdb, dataMallSource: null),
      {'BE12': 30},
    );
  });

  test('should_remember_the_previous_reading_of_a_carpark_missing_this_time', () {
    // Forgetting it would make a carpark still below its level alert again
    // once the proxy answers.
    expect(
      freeLotsToRemember(
        watched: ['BE12', 'LTA-1'],
        previous: {'BE12': 40, 'LTA-1': 5},
        current: {'BE12': 30},
      ),
      {'BE12': 30, 'LTA-1': 5},
    );
  });

  test('should_forget_carparks_no_longer_watched', () {
    // An alert turned back on later should start afresh, as before.
    expect(
      freeLotsToRemember(
        watched: ['BE12'],
        previous: {'BE12': 40, 'B41': 5},
        current: {'BE12': 30},
      ),
      {'BE12': 30},
    );
  });
}
