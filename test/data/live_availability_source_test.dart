import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/data/live_availability_source.dart';

class _CannedAdapter implements HttpClientAdapter {
  _CannedAdapter(this.status, this.body);

  final int status;
  final String body;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
    return ResponseBody.fromString(
      body,
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

DataGovSgLiveAvailabilitySource _sourceWith(_CannedAdapter adapter) =>
    DataGovSgLiveAvailabilitySource(Dio()..httpClientAdapter = adapter);

void main() {
  const validBody =
      '{"items":[{"timestamp":"2026-12-02T22:11:36+08:00","carpark_data":[]}]}';

  test('should_format_query_time_as_singapore_local_time', () {
    expect(
      formatSingaporeQueryTime(DateTime.utc(2026, 12, 2, 16, 5, 9)),
      '2026-12-03T00:05:09',
    );
  });

  test('should_send_date_time_query_for_past_snapshot', () async {
    final adapter = _CannedAdapter(200, validBody);

    await _sourceWith(adapter).fetch(at: DateTime.utc(2026, 12, 2, 1));

    expect(adapter.lastRequest!.queryParameters, {
      'date_time': '2026-12-02T09:00:00',
    });
  });

  test('should_send_no_query_for_latest_snapshot', () async {
    final adapter = _CannedAdapter(200, validBody);

    final snapshot = await _sourceWith(adapter).fetch();

    expect(adapter.lastRequest!.queryParameters, isEmpty);
    expect(snapshot.takenAt, DateTime.utc(2026, 12, 2, 14, 11, 36));
  });

  test('should_report_rate_limited_on_http_429', () async {
    final source = _sourceWith(_CannedAdapter(429, '{"message":"slow down"}'));

    await expectLater(
      source.fetch(),
      throwsA(
        isA<LiveFetchFailure>().having(
          (f) => f.kind,
          'kind',
          LiveFetchFailureKind.rateLimited,
        ),
      ),
    );
  });

  test('should_report_bad_response_on_unexpected_shape', () async {
    final source = _sourceWith(
      _CannedAdapter(200, jsonEncode({'unexpected': true})),
    );

    await expectLater(
      source.fetch(),
      throwsA(
        isA<LiveFetchFailure>().having(
          (f) => f.kind,
          'kind',
          LiveFetchFailureKind.badResponse,
        ),
      ),
    );
  });
}
