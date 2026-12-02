// Builds assets/carparks.json from the HDB Carpark Information dataset on
// data.gov.sg, converting SVY21 coordinates to WGS84.
//
//   dart run tool/build_carparks_json.dart
//
// Run it when the dataset changes (it is refreshed by HDB occasionally) and
// commit the result; the app bundles the file.
import 'dart:convert';
import 'dart:io';

import 'package:hdb_carpark/domain/carpark_info.dart';
import 'package:hdb_carpark/domain/svy21.dart';

const _resourceId = 'd_23f946fa557947f93a8043bbef41dd09';
const _pageSize = 1000;
const _outputPath = 'assets/carparks.json';

Future<void> main() async {
  final client = HttpClient();
  final records = <Map<String, dynamic>>[];
  int? total;
  try {
    while (total == null || records.length < total) {
      final uri = Uri.https('data.gov.sg', '/api/action/datastore_search', {
        'resource_id': _resourceId,
        'limit': '$_pageSize',
        'offset': '${records.length}',
      });
      final request = await client.getUrl(uri);
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        stderr.writeln('HTTP ${response.statusCode} for $uri\n$body');
        exitCode = 1;
        return;
      }
      final result = (jsonDecode(body) as Map<String, dynamic>)['result']
          as Map<String, dynamic>;
      total = result['total'] as int;
      final page = (result['records'] as List).cast<Map<String, dynamic>>();
      if (page.isEmpty) break;
      records.addAll(page);
      stdout.writeln('fetched ${records.length}/$total');
      // data.gov.sg rate-limits keyless calls; stay well under it.
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  } finally {
    client.close();
  }

  final carparks = <Map<String, dynamic>>[];
  final skipped = <String>[];
  for (final record in records) {
    final easting = double.tryParse('${record['x_coord']}');
    final northing = double.tryParse('${record['y_coord']}');
    if (easting == null || northing == null) {
      skipped.add('${record['car_park_no']}');
      continue;
    }
    final location = svy21ToWgs84(easting: easting, northing: northing);
    final info = CarparkInfo.fromAssetJson({
      ...record,
      'lat': double.parse(location.latitude.toStringAsFixed(6)),
      'lng': double.parse(location.longitude.toStringAsFixed(6)),
    });
    carparks.add(info.toAssetJson());
  }
  carparks.sort(
    (a, b) => (a['car_park_no'] as String).compareTo(b['car_park_no'] as String),
  );

  await File(_outputPath).create(recursive: true);
  await File(_outputPath).writeAsString(jsonEncode(carparks));
  stdout.writeln(
    'wrote ${carparks.length} carparks to $_outputPath'
    '${skipped.isEmpty ? '' : '; skipped without coordinates: ${skipped.join(', ')}'}',
  );
}
