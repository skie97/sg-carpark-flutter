/// Static carpark information for every HDB carpark, loaded from the bundled
/// `assets/carparks.json`.
library;

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/carpark_info.dart';

const _assetPath = 'assets/carparks.json';

// DEBT: the brief asks for a weekly runtime refresh of this metadata; for now
// it only changes when tool/build_carparks_json.dart is re-run and shipped.

/// Carparks keyed by number. Fails with [FormatException] only if the bundled
/// asset is corrupt — a build error, so retrying cannot help.
final carparkDirectoryProvider = FutureProvider<Map<String, CarparkInfo>>(
  (_) async {
    final text = await rootBundle.loadString(_assetPath);
    final records = jsonDecode(text) as List<dynamic>;
    return {
      for (final record in records.cast<Map<String, dynamic>>())
        record['car_park_no'] as String: CarparkInfo.fromAssetJson(record),
    };
  },
  retry: (_, _) => null,
);
