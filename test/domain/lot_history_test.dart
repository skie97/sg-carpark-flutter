import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/domain/live_snapshot.dart';
import 'package:hdb_carpark/domain/lot_history.dart';
import 'package:hdb_carpark/domain/lots.dart';

LiveSnapshot _snapshot(DateTime takenAt, Map<String, int> freeCarLots) =>
    LiveSnapshot(
      takenAt: takenAt,
      availability: {
        for (final MapEntry(key: number, value: free) in freeCarLots.entries)
          number: LiveAvailability(
            carparkNumber: number,
            lots: {LotType.car: LotCount(available: free, total: 100)},
            updatedAt: takenAt,
          ),
      },
    );

void main() {
  test('should_return_twelve_slots_on_quarter_hour_boundaries_oldest_first', () {
    final slots = historySlots(DateTime.utc(2026, 12, 2, 14, 11, 36));

    expect(slots, [
      for (var i = 11; i >= 0; i--)
        DateTime.utc(2026, 12, 2, 14).subtract(Duration(minutes: 15 * i)),
    ]);
    expect(slots.first, DateTime.utc(2026, 12, 2, 11, 15));
    expect(slots.last, DateTime.utc(2026, 12, 2, 14));
  });

  test('should_include_now_as_last_slot_when_exactly_on_a_boundary', () {
    final slots = historySlots(DateTime.utc(2026, 12, 2, 14, 15));

    expect(slots.first, DateTime.utc(2026, 12, 2, 11, 30));
    expect(slots.last, DateTime.utc(2026, 12, 2, 14, 15));
  });

  test('should_build_bars_oldest_first_with_current_reading_last', () {
    final now = DateTime.utc(2026, 12, 2, 14, 11, 36);
    final slots = historySlots(now);
    final bars = carLotHistory(
      'BE12',
      slots: slots,
      snapshotsBySlot: {
        for (final (i, slot) in slots.indexed)
          slot: _snapshot(slot, {'BE12': 90 - i * 5}),
      },
      current: _snapshot(now, {'BE12': 30}),
    );

    expect(bars.map((b) => b.at), [...slots, now]);
    expect(bars.map((b) => b.car?.available), [
      90, 85, 80, 75, 70, 65, 60, 55, 50, 45, 40, 35, 30,
    ]);
    expect(bars.last.isCurrent, isTrue);
    expect(bars.first.isCurrent, isFalse);
  });

  test('should_leave_bar_empty_when_slot_snapshot_missing_or_lacks_carpark', () {
    final now = DateTime.utc(2026, 12, 2, 14, 11, 36);
    final slots = historySlots(now);
    final bars = carLotHistory(
      'BE12',
      slots: slots,
      snapshotsBySlot: {
        slots[0]: _snapshot(slots[0], {'BE12': 60}),
        slots[1]: _snapshot(slots[1], {'HE12': 5}),
      },
      current: null,
    );

    expect(bars.map((b) => b.car?.available), [60, ...List.filled(11, null)]);
  });
}
