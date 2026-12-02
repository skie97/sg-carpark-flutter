/// Static information for every HDB carpark, keyed by carpark number.
///
/// Starts from the last refresh saved on the device, or the bundled
/// `assets/carparks.json` when there is none. When that data is a week old
/// (or the bundled file is all there is), it refreshes from data.gov.sg in
/// the background and saves the result. A failed refresh changes nothing and
/// is retried at the next launch.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../core/clock.dart';
import '../domain/carpark_info.dart';
import 'carpark_information_source.dart';

const directoryRefreshInterval = Duration(days: 7);

bool isDirectoryRefreshDue({required DateTime? fetchedAt, required DateTime now}) =>
    fetchedAt == null || now.difference(fetchedAt) >= directoryRefreshInterval;

/// Carparks fetched at runtime, with when they were fetched.
class CachedCarparks {
  const CachedCarparks({required this.fetchedAt, required this.carparks});

  final DateTime fetchedAt;
  final List<CarparkInfo> carparks;
}

/// Where refreshed carparks are kept between launches. An interface because
/// it is the file-system boundary: tests replace it with a fake.
abstract interface class CarparkDirectoryCache {
  /// The saved carparks, or null when none are saved or the file is unreadable.
  Future<CachedCarparks?> read();

  Future<void> write(CachedCarparks carparks);
}

/// A JSON file in the app support directory. A file rather than shared
/// preferences because it is ~0.5 MB, and the background alert isolate reads
/// preferences every 15 minutes.
class FileCarparkDirectoryCache implements CarparkDirectoryCache {
  static const _fileName = 'carparks_cache.json';

  Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/$_fileName');

  @override
  Future<CachedCarparks?> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      final json = jsonDecode(await file.readAsString());
      if (json case {
        'fetched_at': final String fetchedAt,
        'carparks': final List<dynamic> records,
      }) {
        return CachedCarparks(
          fetchedAt: DateTime.parse(fetchedAt),
          carparks: [
            for (final record in records.cast<Map<String, dynamic>>())
              CarparkInfo.fromAssetJson(record),
          ],
        );
      }
      return null;
    } on FormatException {
      return null; // Unreadable: fall back to the bundled file and refresh.
    } on FileSystemException {
      return null;
    }
  }

  @override
  Future<void> write(CachedCarparks carparks) async {
    final file = await _file();
    await file.writeAsString(
      jsonEncode({
        'fetched_at': carparks.fetchedAt.toUtc().toIso8601String(),
        'carparks': [for (final c in carparks.carparks) c.toAssetJson()],
      }),
    );
  }
}

/// The bundled carparks. Fails with [FormatException] only if the asset is
/// corrupt — a build error, so retrying cannot help.
final bundledCarparksProvider = FutureProvider<List<CarparkInfo>>(
  (_) async {
    final text = await rootBundle.loadString('assets/carparks.json');
    return [
      for (final record in (jsonDecode(text) as List).cast<Map<String, dynamic>>())
        CarparkInfo.fromAssetJson(record),
    ];
  },
  retry: (_, _) => null,
);

final carparkDirectoryCacheProvider = Provider<CarparkDirectoryCache>(
  (_) => FileCarparkDirectoryCache(),
);

final carparkInformationSourceProvider = Provider<CarparkInformationSource>(
  (_) => DataGovSgCarparkInformationSource(log: debugPrint),
);

class CarparkDirectoryNotifier extends AsyncNotifier<Map<String, CarparkInfo>> {
  /// Completes when the background refresh started by [build] has finished
  /// (at once when none was due).
  Future<void> refreshing = Future.value();

  @override
  Future<Map<String, CarparkInfo>> build() async {
    final cached = await ref.read(carparkDirectoryCacheProvider).read();
    final List<CarparkInfo> carparks =
        cached?.carparks ?? await ref.read(bundledCarparksProvider.future);
    final now = ref.read(clockProvider)();
    if (isDirectoryRefreshDue(fetchedAt: cached?.fetchedAt, now: now)) {
      refreshing = _refresh(now);
    }
    return _byNumber(carparks);
  }

  Future<void> _refresh(DateTime now) async {
    // Let build() return first, so the screens get the current data at once.
    await Future<void>.delayed(Duration.zero);
    final List<CarparkInfo> fetched;
    try {
      fetched = await ref.read(carparkInformationSourceProvider).fetchAll();
    } on CarparkInformationFailure catch (failure) {
      debugPrint('carpark-info refresh failed: ${failure.detail}');
      return;
    }
    if (fetched.isEmpty || !ref.mounted) return;
    state = AsyncData(_byNumber(fetched));
    try {
      await ref
          .read(carparkDirectoryCacheProvider)
          .write(CachedCarparks(fetchedAt: now, carparks: fetched));
    } on FileSystemException catch (error) {
      // Only costs a repeat refresh at the next launch.
      debugPrint('carpark-info cache write failed: ${error.message}');
    }
  }

  static Map<String, CarparkInfo> _byNumber(List<CarparkInfo> carparks) => {
    for (final c in carparks) c.number: c,
  };
}

final carparkDirectoryProvider =
    AsyncNotifierProvider<CarparkDirectoryNotifier, Map<String, CarparkInfo>>(
      CarparkDirectoryNotifier.new,
      retry: (_, _) => null,
    );
