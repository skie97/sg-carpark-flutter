import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/data/data_mall_availability_source.dart';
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

const _url = 'https://example.lambda-url.ap-southeast-1.on.aws/';

ProxyDataMallAvailabilitySource _sourceWith(_CannedAdapter adapter) =>
    ProxyDataMallAvailabilitySource(_url, Dio()..httpClientAdapter = adapter);

void main() {
  test('should_get_the_proxy_url_and_parse_its_snapshot', () async {
    final adapter = _CannedAdapter(
      200,
      '{"fetched_at":"2026-12-05T17:04:03+08:00","carparks":[{"id":"1",'
      '"agency":"LTA","name":"Suntec City","area":"Marina","lat":1.29,'
      '"lng":103.85,"lots":{"C":1525}}]}',
    );

    final snapshot = await _sourceWith(adapter).fetch();

    expect(adapter.lastRequest!.uri.toString(), _url);
    expect(snapshot.carparks.keys, ['LTA-1']);
  });

  test('should_fail_with_network_when_the_proxy_answers_502', () async {
    // The proxy's own answer when DataMall is down and it has no copy.
    final source = _sourceWith(_CannedAdapter(502, '{"error":"DataMall unavailable"}'));

    await expectLater(
      source.fetch(),
      throwsA(
        isA<LiveFetchFailure>().having((f) => f.kind, 'kind', LiveFetchFailureKind.network),
      ),
    );
  });

  test('should_fail_with_bad_response_for_an_unexpected_body', () async {
    final source = _sourceWith(_CannedAdapter(200, '{"carparks":[]}'));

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
