import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/data/carpark_information_source.dart';

void main() {
  test('should_convert_dataset_record_svy21_coordinates_to_wgs84', () {
    final info = carparkInfoFromDatasetRecord({
      'car_park_no': 'ACB',
      'address': 'BLK 270/271 ALBERT CENTRE BASEMENT CAR PARK',
      'x_coord': '30314.7936',
      'y_coord': '31490.4942',
      'car_park_type': 'BASEMENT CAR PARK',
      'type_of_parking_system': 'ELECTRONIC PARKING',
      'short_term_parking': 'WHOLE DAY',
      'free_parking': 'NO',
      'night_parking': 'YES',
      'car_park_decks': '1',
      'gantry_height': '1.80',
      'car_park_basement': 'Y',
    });

    expect(info, isNotNull);
    expect(info!.number, 'ACB');
    expect(info.location.latitude, closeTo(1.301063, 1e-6));
    expect(info.location.longitude, closeTo(103.854118, 1e-6));
    expect(info.gantryHeightMetres, 1.8);
    expect(info.hasBasement, isTrue);
  });

  test('should_skip_dataset_record_without_coordinates', () {
    expect(
      carparkInfoFromDatasetRecord({'car_park_no': 'X1', 'x_coord': '', 'y_coord': ''}),
      isNull,
    );
  });
}
