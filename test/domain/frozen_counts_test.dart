import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/domain/frozen_counts.dart';
import 'package:hdb_carpark/domain/live_snapshot.dart';
import 'package:hdb_carpark/domain/lots.dart';

LiveSnapshot _snapshot(Map<String, Map<LotType, (int, int)>> carparks) =>
    LiveSnapshot(
      takenAt: DateTime.utc(2026, 12, 3),
      availability: {
        for (final MapEntry(key: number, value: lots) in carparks.entries)
          number: LiveAvailability(
            carparkNumber: number,
            lots: {
              for (final MapEntry(key: type, value: (free, total)) in lots.entries)
                type: LotCount(available: free, total: total),
            },
            updatedAt: DateTime.utc(2026, 12, 3),
          ),
      },
    );

void main() {
  test('should_flag_carpark_whose_every_lot_type_is_identical_in_all_snapshots', () {
    final same = _snapshot({
      'TB23': {LotType.car: (27, 50), LotType.motorcycle: (38, 38)},
    });

    expect(frozenCarparks([same, same, same, same]), {'TB23'});
  });

  test('should_flag_a_carpark_stuck_at_zero_everywhere', () {
    final same = _snapshot({
      'BM28': {LotType.car: (0, 44), LotType.motorcycle: (0, 40)},
    });

    expect(frozenCarparks([same, same, same]), {'BM28'});
  });

  test('should_not_flag_when_any_lot_type_changed', () {
    final before = _snapshot({
      'BE12': {LotType.car: (30, 105), LotType.motorcycle: (10, 66)},
    });
    final after = _snapshot({
      'BE12': {LotType.car: (30, 105), LotType.motorcycle: (11, 66)},
    });

    expect(frozenCarparks([after, before, before]), isEmpty);
  });

  test('should_give_no_verdict_when_a_snapshot_is_missing', () {
    final same = _snapshot({
      'TB23': {LotType.car: (27, 50)},
    });

    expect(frozenCarparks([same, same, null]), isEmpty);
  });

  test('should_not_flag_a_carpark_absent_from_an_earlier_snapshot', () {
    final now = _snapshot({
      'TB23': {LotType.car: (27, 50)},
    });
    final earlier = _snapshot({});

    expect(frozenCarparks([now, now, earlier]), isEmpty);
  });
}
