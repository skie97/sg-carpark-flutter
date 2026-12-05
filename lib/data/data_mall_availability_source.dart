/// Fetches LTA mall and URA carparks from the app's DataMall proxy (`proxy/`),
/// which holds the DataMall key so the app never does.
library;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config.dart';
import '../domain/data_mall_snapshot.dart';
import 'live_availability_source.dart';
import 'json_requests.dart';

/// Source of DataMall snapshots. An interface because it is the network
/// boundary: tests replace it with a fake.
abstract interface class DataMallAvailabilitySource {
  /// The proxy's current snapshot. Throws [LiveFetchFailure].
  Future<DataMallSnapshot> fetch();
}

/// The proxy behind an AWS Lambda Function URL. It answers every path the
/// same way, caches for 60 s, and says 502 when DataMall is down and it has
/// no earlier copy. Requests are logged as `mall-api GET live → 200 in 90 ms`.
class ProxyDataMallAvailabilitySource implements DataMallAvailabilitySource {
  ProxyDataMallAvailabilitySource(this._url, [Dio? dio])
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              // A cold Lambda reads about 6 DataMall pages before answering.
              receiveTimeout: const Duration(seconds: 30),
            ),
          ) {
    logRequests(_dio, label: 'mall-api', describe: (_) => 'live');
  }

  final String _url;
  final Dio _dio;

  @override
  Future<DataMallSnapshot> fetch() => getJsonObject(_dio, _url, DataMallSnapshot.parse);
}

/// Null when no proxy URL was supplied at build time.
final dataMallAvailabilitySourceProvider = Provider<DataMallAvailabilitySource?>(
  (_) => AppConfig.mallAvailabilityUrl.isEmpty
      ? null
      : ProxyDataMallAvailabilitySource(AppConfig.mallAvailabilityUrl),
);
