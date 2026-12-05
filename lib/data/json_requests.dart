/// How the live sources (data.gov.sg and the DataMall proxy) make requests:
/// a JSON GET whose every failure is a [LiveFetchFailure], and one log line
/// per request.
library;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'live_availability_source.dart';

/// GETs [url] and hands the JSON object to [parse].
///
/// Throws [LiveFetchFailure]: rateLimited for HTTP 429, network for no
/// connection, a timeout or another error status, and badResponse for a body
/// that isn't a JSON object or that [parse] rejects with a [FormatException].
Future<T> getJsonObject<T>(
  Dio dio,
  String url,
  T Function(Map<String, dynamic> json) parse, {
  Map<String, dynamic>? queryParameters,
}) async {
  final Response<Object?> response;
  try {
    response = await dio.get<Object?>(url, queryParameters: queryParameters);
  } on DioException catch (error) {
    final status = error.response?.statusCode;
    throw LiveFetchFailure(
      status == 429 ? LiveFetchFailureKind.rateLimited : LiveFetchFailureKind.network,
      status == null ? error.type.name : 'HTTP $status',
    );
  }
  final body = response.data;
  if (body is! Map<String, dynamic>) {
    throw const LiveFetchFailure(LiveFetchFailureKind.badResponse, 'not a JSON object');
  }
  try {
    return parse(body);
  } on FormatException catch (error) {
    throw LiveFetchFailure(LiveFetchFailureKind.badResponse, error.message);
  }
}

/// Logs one line per request (`carpark-api GET live → 200 in 640 ms`) with
/// debugPrint, so it shows in the `flutter run` console and `adb logcat`.
/// That is how the one-call-a-minute rules and failure reasons are checked
/// on a device.
///
/// [label] starts the line; [describe] says which request it was (e.g.
/// `live` or a past time).
void logRequests(
  Dio dio, {
  required String label,
  required String Function(RequestOptions options) describe,
}) {
  void log(RequestOptions options, String outcome) {
    final startedAt = options.extra['startedAt'];
    final elapsed = startedAt is DateTime
        ? ' in ${DateTime.now().difference(startedAt).inMilliseconds} ms'
        : '';
    debugPrint('$label GET ${describe(options)} → $outcome$elapsed');
  }

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        options.extra['startedAt'] = DateTime.now();
        handler.next(options);
      },
      onResponse: (response, handler) {
        log(response.requestOptions, '${response.statusCode}');
        handler.next(response);
      },
      onError: (error, handler) {
        log(
          error.requestOptions,
          error.response?.statusCode?.toString() ?? error.type.name,
        );
        handler.next(error);
      },
    ),
  );
}
