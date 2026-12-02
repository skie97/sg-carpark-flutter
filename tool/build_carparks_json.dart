// Builds assets/carparks.json from the HDB Carpark Information dataset on
// data.gov.sg, converting SVY21 coordinates to WGS84.
//
//   dart run tool/build_carparks_json.dart
//
// The app also refreshes this data weekly at runtime (the same source class
// does both), so re-run this only to ship fresher data for first launch.
import 'dart:convert';
import 'dart:io';

import 'package:hdb_carpark/data/carpark_information_source.dart';

const _outputPath = 'assets/carparks.json';

Future<void> main() async {
  final source = DataGovSgCarparkInformationSource(log: stdout.writeln);
  try {
    final carparks = await source.fetchAll();
    await File(_outputPath).create(recursive: true);
    await File(_outputPath).writeAsString(
      jsonEncode([for (final c in carparks) c.toAssetJson()]),
    );
    stdout.writeln('wrote ${carparks.length} carparks to $_outputPath');
  } on CarparkInformationFailure catch (failure) {
    stderr.writeln('could not fetch carparks: ${failure.detail}');
    exitCode = 1;
  }
}
