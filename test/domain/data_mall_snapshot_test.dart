import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/domain/carpark.dart';
import 'package:hdb_carpark/domain/data_mall_snapshot.dart';
import 'package:hdb_carpark/domain/lots.dart';
import 'package:latlong2/latlong.dart';

Map<String, dynamic> _body(List<Map<String, dynamic>> carparks) => {
  'fetched_at': '2026-12-05T17:04:03+08:00',
  'carparks': carparks,
};

Map<String, dynamic> _row({
  String id = '1',
  String agency = 'LTA',
  Object? lat = 1.29375,
  Object? lng = 103.85718,
  Map<String, dynamic> lots = const {'C': 1525},
}) => {
  'id': id,
  'agency': agency,
  'name': 'Suntec City',
  'area': 'Marina',
  'lat': lat,
  'lng': lng,
  'lots': lots,
};

void main() {
  test('should_parse_carpark_and_free_lots_without_totals', () {
    final snapshot = DataMallSnapshot.parse(_body([_row()]));

    final suntec = snapshot.carparks['LTA-1']!;
    expect(suntec.name, 'Suntec City');
    expect(suntec.area, 'Marina');
    expect(suntec.agency, DataMallAgency.lta);
    expect(suntec.location, const LatLng(1.29375, 103.85718));
    expect(snapshot.live.availabilityOf('LTA-1')!.car, const LotCount.freeOnly(1525));
  });

  test('should_time_every_reading_at_fetched_at', () {
    final snapshot = DataMallSnapshot.parse(_body([_row()]));

    final fetchedAt = DateTime.utc(2026, 12, 5, 9, 4, 3);
    expect(snapshot.fetchedAt, fetchedAt);
    expect(snapshot.live.takenAt, fetchedAt);
    expect(snapshot.live.availabilityOf('LTA-1')!.updatedAt, fetchedAt);
  });

  test('should_prefix_ids_with_agency_so_they_never_clash_with_hdb_numbers', () {
    final snapshot = DataMallSnapshot.parse(
      _body([_row(id: 'A0007', agency: 'URA'), _row(id: '1')]),
    );

    expect(snapshot.carparks.keys, containsAll(['URA-A0007', 'LTA-1']));
    expect(snapshot.carparks['URA-A0007']!.agency, DataMallAgency.ura);
    expect(DataMallCarpark.isDataMallId('URA-A0007'), isTrue);
    expect(DataMallCarpark.isDataMallId('BE12'), isFalse);
  });

  test('should_keep_every_known_lot_type_and_ignore_others', () {
    final snapshot = DataMallSnapshot.parse(
      _body([
        _row(lots: {'C': 224, 'Y': 0, 'H': 3, 'S': 9}),
      ]),
    );

    expect(snapshot.live.availabilityOf('LTA-1')!.lots, {
      LotType.car: const LotCount.freeOnly(224),
      LotType.motorcycle: const LotCount.freeOnly(0),
      LotType.heavyVehicle: const LotCount.freeOnly(3),
    });
  });

  test('should_drop_carparks_without_a_location', () {
    final snapshot = DataMallSnapshot.parse(
      _body([_row(id: '1', lat: null, lng: null), _row(id: '2')]),
    );

    expect(snapshot.carparks.keys, ['LTA-2']);
    expect(snapshot.live.availabilityOf('LTA-1'), isNull);
  });

  test('should_drop_rows_with_an_unknown_agency_or_no_id', () {
    final snapshot = DataMallSnapshot.parse(
      _body([_row(agency: 'HDB'), {..._row(), 'id': null}]),
    );

    expect(snapshot.carparks, isEmpty);
  });

  test('should_list_a_carpark_with_no_usable_lots_without_live_data', () {
    final snapshot = DataMallSnapshot.parse(
      _body([
        _row(lots: {'C': 'lots'}),
      ]),
    );

    expect(snapshot.carparks.keys, ['LTA-1']);
    expect(snapshot.live.availabilityOf('LTA-1'), isNull);
  });

  test('should_reject_a_body_without_fetched_at_or_carparks', () {
    expect(
      () => DataMallSnapshot.parse({'carparks': <Object>[]}),
      throwsFormatException,
    );
    expect(
      () => DataMallSnapshot.parse({'fetched_at': '2026-12-05T17:04:03+08:00'}),
      throwsFormatException,
    );
  });
}
