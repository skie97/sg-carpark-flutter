/// Fetches live carpark availability snapshots from data.gov.sg.
library;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config.dart';
import '../domain/live_snapshot.dart';
import 'json_requests.dart';

enum LiveFetchFailureKind {
  /// HTTP 429: data.gov.sg's per-10-second rate limit was exceeded.
  rateLimited,

  /// No connection, timeout, or a 5xx.
  network,

  /// A response that isn't the expected JSON shape.
  badResponse,
}

/// Why a fetch failed. Every failure from [LiveAvailabilitySource.fetch], and
/// from the DataMall proxy's source, is one of these.
class LiveFetchFailure implements Exception {
  const LiveFetchFailure(this.kind, [this.detail]);

  final LiveFetchFailureKind kind;
  final String? detail;

  @override
  String toString() => 'LiveFetchFailure($kind${detail == null ? '' : ': $detail'})';
}

/// Source of snapshots. An interface because it is the network boundary:
/// tests replace it with a fake.
abstract interface class LiveAvailabilitySource {
  /// The latest snapshot, or with [at] the snapshot nearest that time.
  /// Throws [LiveFetchFailure].
  Future<LiveSnapshot> fetch({DateTime? at});
}

/// data.gov.sg v1 implementation. Every request is logged as one line
/// (`carpark-api GET live → 200 in 640 ms`; see json_requests.dart).
class DataGovSgLiveAvailabilitySource implements LiveAvailabilitySource {
  DataGovSgLiveAvailabilitySource([Dio? dio])
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 20),
              headers: {
                if (AppConfig.dataGovSgApiKey.isNotEmpty)
                  AppConfig.apiKeyHeader: AppConfig.dataGovSgApiKey,
              },
            ),
          ) {
    logRequests(
      _dio,
      label: 'carpark-api',
      describe: (options) => '${options.queryParameters['date_time'] ?? 'live'}',
    );
  }

  final Dio _dio;

  @override
  Future<LiveSnapshot> fetch({DateTime? at}) => getJsonObject(
    _dio,
    AppConfig.liveAvailabilityUrl,
    LiveSnapshot.parse,
    queryParameters: {if (at != null) 'date_time': formatSingaporeQueryTime(at)},
  );
}

/// The `date_time` query format: Singapore local time, `YYYY-MM-DDTHH:mm:ss`.
String formatSingaporeQueryTime(DateTime time) {
  final sgt = time.toUtc().add(const Duration(hours: 8));
  String two(int value) => value.toString().padLeft(2, '0');
  return '${sgt.year}-${two(sgt.month)}-${two(sgt.day)}'
      'T${two(sgt.hour)}:${two(sgt.minute)}:${two(sgt.second)}';
}

final liveAvailabilitySourceProvider = Provider<LiveAvailabilitySource>(
  (_) => DataGovSgLiveAvailabilitySource(),
);
