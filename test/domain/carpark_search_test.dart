import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/domain/carpark.dart';
import 'package:hdb_carpark/domain/carpark_search.dart';
import 'package:latlong2/latlong.dart';

import 'carpark_fixtures.dart';

void main() {
  final directory = [
    carpark('BE12', address: 'BLK 110 BEDOK NORTH STREET 2'),
    carpark('BE14', address: 'BLK 205 BEDOK NORTH STREET 1'),
    carpark('BE3', address: 'BLK 4 BEDOK SOUTH AVENUE 1'),
    carpark('ABE1', address: 'BLK 1 ANG MO KIO'),
    carpark('HE12', address: 'BLK 78/81 REDHILL LANE'),
  ];

  List<String> numbers(List results) => [for (final c in results) c.id];

  test('should_prefix_match_carpark_number_case_insensitively', () {
    final results = searchCarparks(directory, 'be1', SearchMode.carparkNumber);

    expect(numbers(results), ['BE12', 'BE14']);
  });

  test('should_substring_match_street_ignoring_case_and_extra_spaces', () {
    final results = searchCarparks(
      directory,
      '  bedok   north ',
      SearchMode.street,
    );

    expect(numbers(results), unorderedEquals(['BE12', 'BE14']));
  });

  test('should_not_match_street_in_carpark_number_mode', () {
    expect(searchCarparks(directory, 'bedok', SearchMode.carparkNumber), isEmpty);
  });

  test('should_not_match_carpark_number_in_street_mode', () {
    expect(searchCarparks(directory, 'BE1', SearchMode.street), isEmpty);
  });

  test('should_list_number_matches_before_street_matches_in_all_mode', () {
    final mixed = [
      carpark('RED1', address: 'BLK 9 HE1 ROAD'),
      carpark('HE12', address: 'BLK 78 REDHILL LANE'),
    ];

    expect(numbers(searchCarparks(mixed, 'he1', SearchMode.all)), [
      'HE12',
      'RED1',
    ]);
  });

  test('should_rank_exact_number_match_first', () {
    final list = [carpark('BE12'), carpark('BE1')];

    expect(numbers(searchCarparks(list, 'BE1', SearchMode.carparkNumber)), [
      'BE1',
      'BE12',
    ]);
  });

  test('should_order_street_matches_by_distance_when_location_known', () {
    final here = const LatLng(1.3330, 103.9330);
    final streets = [
      carpark('FAR', address: 'BLK 1 BEDOK NORTH RD', location: const LatLng(1.3400, 103.9330)),
      carpark('NEAR', address: 'BLK 9 BEDOK NORTH ST', location: const LatLng(1.3335, 103.9330)),
      carpark('MID', address: 'BLK 5 BEDOK NORTH AVE', location: const LatLng(1.3360, 103.9330)),
    ];

    final results = searchCarparks(streets, 'bedok north', SearchMode.street, near: here);

    expect(numbers(results), ['NEAR', 'MID', 'FAR']);
  });

  test('should_keep_number_matches_in_number_order_when_location_known', () {
    final list = [
      carpark('BE12', location: const LatLng(1.30, 103.80)),
      carpark('BE1', location: const LatLng(1.40, 103.90)),
    ];

    final results = searchCarparks(
      list,
      'BE1',
      SearchMode.carparkNumber,
      near: const LatLng(1.30, 103.80),
    );

    expect(numbers(results), ['BE1', 'BE12']);
  });

  test('should_return_nothing_for_blank_query', () {
    expect(searchCarparks(directory, '   ', SearchMode.all), isEmpty);
  });

  group('DataMall carparks', () {
    final suntec = dataMallCarpark('1', name: 'Suntec City', area: 'Marina');
    final angullia = dataMallCarpark(
      'A0007',
      name: 'ANGULLIA PARK OFF ST',
      area: '',
      agency: DataMallAgency.ura,
    );
    final mixed = [...directory, suntec, angullia];

    test('should_match_development_name_in_all_and_street_modes', () {
      expect(numbers(searchCarparks(mixed, 'suntec', SearchMode.all)), ['LTA-1']);
      expect(numbers(searchCarparks(mixed, 'angullia', SearchMode.street)), ['URA-A0007']);
    });

    test('should_match_area', () {
      expect(numbers(searchCarparks(mixed, 'marina', SearchMode.all)), ['LTA-1']);
    });

    test('should_not_match_datamall_ids_as_carpark_numbers', () {
      expect(searchCarparks(mixed, 'A0007', SearchMode.carparkNumber), isEmpty);
      expect(searchCarparks(mixed, 'LTA', SearchMode.all), isEmpty);
    });
  });
}
