import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/domain/carpark_info.dart';

void main() {
  final assetRecord = {
    'car_park_no': 'ACB',
    'address': 'BLK 270/271 ALBERT CENTRE BASEMENT CAR PARK',
    'lat': 1.301063,
    'lng': 103.854118,
    'car_park_type': 'BASEMENT CAR PARK',
    'type_of_parking_system': 'ELECTRONIC PARKING',
    'short_term_parking': 'WHOLE DAY',
    'free_parking': 'NO',
    'night_parking': 'YES',
    'car_park_decks': '1',
    'gantry_height': '1.8',
    'car_park_basement': 'Y',
  };

  test('should_parse_bundled_asset_record', () {
    final info = CarparkInfo.fromAssetJson(assetRecord);

    expect(info.number, 'ACB');
    expect(info.location.latitude, 1.301063);
    expect(info.decks, 1);
    expect(info.gantryHeightMetres, 1.8);
    expect(info.hasBasement, isTrue);
    expect(info.offersFreeParking, isFalse);
    expect(info.offersNightParking, isTrue);
  });

  test('should_treat_zero_gantry_height_as_unknown', () {
    final info = CarparkInfo.fromAssetJson({
      ...assetRecord,
      'gantry_height': '0.00',
    });

    expect(info.gantryHeightMetres, isNull);
  });

  test('should_round_trip_through_asset_json', () {
    final info = CarparkInfo.fromAssetJson(assetRecord);

    expect(CarparkInfo.fromAssetJson(info.toAssetJson()), info);
  });

  test('should_throw_format_exception_when_coordinates_missing', () {
    expect(
      () => CarparkInfo.fromAssetJson({...assetRecord}..remove('lat')),
      throwsFormatException,
    );
  });
}
