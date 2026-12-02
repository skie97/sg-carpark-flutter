/// Fetches live carpark availability snapshots from data.gov.sg.
library;

import 'dart:developer' as developer;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config.dart';
import '../domain/live_snapshot.dart';

enum LiveFetchFailureKind {
  /// HTTP 429: data.gov.sg's per-10-second rate limit was exceeded.
  rateLimited,

  /// No connection, timeout, or a 5xx.
  network,

  /// A response that isn't the expected JSON shape.
  badResponse,
}

/// Why a fetch failed. Every failure from [LiveAvailabilitySource.fetch] is one
/// of these.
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

/// data.gov.sg v1 implementation. Every request is logged (method, query,
/// status) so the one-live-call-per-minute rule can be checked in the console.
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
    _dio.interceptors.add(
      LogInterceptor(
        request: true,
        requestHeader: false,
        responseHeader: false,
        logPrint: (line) => developer.log('$line', name: 'carpark-api'),
      ),
    );
  }

  final Dio _dio;

  @override
  Future<LiveSnapshot> fetch({DateTime? at}) async {
    final Response<Object?> response;
    try {
      response = await _dio.get<Object?>(
        AppConfig.liveAvailabilityUrl,
        queryParameters: {if (at != null) 'date_time': formatSingaporeQueryTime(at)},
      );
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      throw LiveFetchFailure(
        status == 429
            ? LiveFetchFailureKind.rateLimited
            : LiveFetchFailureKind.network,
        status == null ? error.type.name : 'HTTP $status',
      );
    }
    final body = response.data;
    if (body is! Map<String, dynamic>) {
      throw const LiveFetchFailure(LiveFetchFailureKind.badResponse, 'not a JSON object');
    }
    try {
      return LiveSnapshot.parse(body);
    } on FormatException catch (error) {
      throw LiveFetchFailure(LiveFetchFailureKind.badResponse, error.message);
    }
  }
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
