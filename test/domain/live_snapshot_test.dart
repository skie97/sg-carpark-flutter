import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/domain/live_snapshot.dart';
import 'package:hdb_carpark/domain/lots.dart';

Map<String, dynamic> _response(List<Map<String, dynamic>> carparkData) => {
  'items': [
    {'timestamp': '2026-12-02T22:11:36+08:00', 'carpark_data': carparkData},
  ],
};

Map<String, dynamic> _entry(
  String number,
  String updated,
  List<List<String>> lots,
) => {
  'carpark_number': number,
  'update_datetime': updated,
  'carpark_info': [
    for (final lot in lots)
      {'lot_type': lot[0], 'lots_available': lot[1], 'total_lots': lot[2]},
  ],
};

void main() {
  test('should_parse_string_lot_numbers_into_counts', () {
    final snapshot = LiveSnapshot.parse(
      _response([
        _entry('HE12', '2026-12-02T22:11:24', [
          ['C', '30', '105'],
        ]),
      ]),
    );

    final he12 = snapshot.availabilityOf('HE12')!;
    expect(he12.lots[LotType.car], const LotCount(available: 30, total: 105));
  });

  test('should_read_timestamps_as_singapore_time', () {
    final snapshot = LiveSnapshot.parse(
      _response([
        _entry('HE12', '2026-12-02T22:11:24', [
          ['C', '30', '105'],
        ]),
      ]),
    );

    expect(snapshot.takenAt, DateTime.utc(2026, 12, 2, 14, 11, 36));
    expect(
      snapshot.availabilityOf('HE12')!.updatedAt,
      DateTime.utc(2026, 12, 2, 14, 11, 24),
    );
  });

  test('should_merge_duplicate_carpark_numbers_by_lot_type', () {
    // Real shape seen for C14M: car lots in one entry, motorcycle and heavy in another.
    final snapshot = LiveSnapshot.parse(
      _response([
        _entry('C14M', '2026-12-02T22:04:17', [
          ['C', '22', '212'],
        ]),
        _entry('C14M', '2026-12-02T22:05:17', [
          ['Y', '10', '66'],
          ['H', '0', '1'],
        ]),
      ]),
    );

    final lots = snapshot.availabilityOf('C14M')!.lots;
    expect(lots[LotType.car], const LotCount(available: 22, total: 212));
    expect(lots[LotType.motorcycle], const LotCount(available: 10, total: 66));
    expect(lots[LotType.heavyVehicle], const LotCount(available: 0, total: 1));
  });

  test('should_keep_latest_reading_when_lot_type_is_duplicated', () {
    final snapshot = LiveSnapshot.parse(
      _response([
        _entry('JB1', '2026-12-02T22:10:00', [
          ['C', '50', '100'],
        ]),
        _entry('JB1', '2026-05-07T14:39:09', [
          ['C', '99', '100'],
        ]),
      ]),
    );

    final jb1 = snapshot.availabilityOf('JB1')!;
    expect(jb1.lots[LotType.car]!.available, 50);
    expect(jb1.updatedAt, DateTime.utc(2026, 12, 2, 14, 10));
  });

  test('should_take_updated_time_from_car_reading_when_present', () {
    final snapshot = LiveSnapshot.parse(
      _response([
        _entry('X1', '2026-12-02T21:00:00', [
          ['C', '5', '100'],
        ]),
        _entry('X1', '2026-12-02T22:10:00', [
          ['Y', '5', '10'],
        ]),
      ]),
    );

    expect(
      snapshot.availabilityOf('X1')!.updatedAt,
      DateTime.utc(2026, 12, 2, 13),
    );
  });

  test('should_ignore_unknown_lot_types_and_unparseable_numbers', () {
    final snapshot = LiveSnapshot.parse(
      _response([
        _entry('JM33', '2026-12-02T22:10:06', [
          ['C', '128', '299'],
          ['S', '0', '0'],
          ['Y', 'n/a', '10'],
        ]),
      ]),
    );

    expect(snapshot.availabilityOf('JM33')!.lots.keys, [LotType.car]);
  });

  test('should_omit_carpark_with_no_usable_lots', () {
    final snapshot = LiveSnapshot.parse(
      _response([
        _entry('ZZ1', '2026-12-02T22:10:06', [
          ['S', '0', '0'],
        ]),
      ]),
    );

    expect(snapshot.availabilityOf('ZZ1'), isNull);
  });

  test('should_have_no_car_count_when_only_motorcycle_lots_reported', () {
    final snapshot = LiveSnapshot.parse(
      _response([
        _entry('M1', '2026-12-02T22:10:06', [
          ['Y', '3', '20'],
        ]),
      ]),
    );

    expect(snapshot.availabilityOf('M1')!.car, isNull);
  });

  test('should_throw_format_exception_when_items_missing', () {
    expect(
      () => LiveSnapshot.parse({'message': 'oops'}),
      throwsFormatException,
    );
  });

  test('should_be_stale_when_update_older_than_thirty_minutes', () {
    final availability = LiveAvailability(
      carparkNumber: 'A1',
      lots: const {LotType.car: LotCount(available: 1, total: 2)},
      updatedAt: DateTime.utc(2026, 12, 2, 12),
    );

    expect(availability.isStaleAt(DateTime.utc(2026, 12, 2, 12, 30)), isFalse);
    expect(availability.isStaleAt(DateTime.utc(2026, 12, 2, 12, 31)), isTrue);
  });
}
