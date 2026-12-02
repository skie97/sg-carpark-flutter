/// Fetches the HDB Carpark Information dataset from data.gov.sg and converts
/// it to [CarparkInfo], with SVY21 coordinates converted to WGS84.
///
/// Used by the app's weekly refresh and by `tool/build_carparks_json.dart`,
/// so the bundled asset and a refreshed cache are built the same way. Plain
/// Dart (no Flutter imports) so the tool can run it with `dart run`.
library;

import 'package:dio/dio.dart';

import '../domain/carpark_info.dart';
import '../domain/svy21.dart';

const _datastoreSearchUrl = 'https://data.gov.sg/api/action/datastore_search';
const _resourceId = 'd_23f946fa557947f93a8043bbef41dd09';
const _pageSize = 1000;

/// Keyless datastore search allows 4 calls per 10 s; one every 3 s stays clear.
const _pageSpacing = Duration(seconds: 3);

/// Why the dataset couldn't be fetched: HTTP status, network error type, or
/// an unexpected response shape.
class CarparkInformationFailure implements Exception {
  const CarparkInformationFailure(this.detail);

  final String detail;

  @override
  String toString() => 'CarparkInformationFailure($detail)';
}

/// Source of every carpark's static information. An interface because it is
/// the network boundary: tests replace it with a fake.
abstract interface class CarparkInformationSource {
  /// Every carpark with coordinates. Throws [CarparkInformationFailure].
  Future<List<CarparkInfo>> fetchAll();
}

class DataGovSgCarparkInformationSource implements CarparkInformationSource {
  DataGovSgCarparkInformationSource({Dio? dio, this.log})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 30),
            ),
          );

  final Dio _dio;

  /// Progress lines (`carpark-info fetched 1000/2276`); null for silence.
  final void Function(String line)? log;

  @override
  Future<List<CarparkInfo>> fetchAll() async {
    final records = <Map<String, dynamic>>[];
    int? total;
    while (total == null || records.length < total) {
      if (records.isNotEmpty) await Future<void>.delayed(_pageSpacing);
      final Response<Object?> response;
      try {
        response = await _dio.get<Object?>(
          _datastoreSearchUrl,
          queryParameters: {
            'resource_id': _resourceId,
            'limit': _pageSize,
            'offset': records.length,
          },
        );
      } on DioException catch (error) {
        final status = error.response?.statusCode;
        throw CarparkInformationFailure(
          status == null ? error.type.name : 'HTTP $status',
        );
      }
      final (pageTotal, page) = _parsePage(response.data);
      total = pageTotal;
      if (page.isEmpty) break;
      records.addAll(page);
      log?.call('carpark-info fetched ${records.length}/$total');
    }

    final carparks = [
      for (final record in records) ?carparkInfoFromDatasetRecord(record),
    ]..sort((a, b) => a.number.compareTo(b.number));
    final skipped = records.length - carparks.length;
    if (skipped > 0) log?.call('carpark-info skipped $skipped without coordinates');
    return carparks;
  }

  static (int, List<Map<String, dynamic>>) _parsePage(Object? body) {
    if (body case {
      'result': {'total': final int total, 'records': final List<dynamic> records},
    }) {
      return (total, records.whereType<Map<String, dynamic>>().toList());
    }
    throw const CarparkInformationFailure('unexpected datastore_search response');
  }
}

/// One dataset record as [CarparkInfo], or null when it has no usable
/// coordinates (a few carparks have none and can't be placed on the map).
CarparkInfo? carparkInfoFromDatasetRecord(Map<String, dynamic> record) {
  final easting = double.tryParse('${record['x_coord']}');
  final northing = double.tryParse('${record['y_coord']}');
  if (easting == null || northing == null) return null;
  final location = svy21ToWgs84(easting: easting, northing: northing);
  return CarparkInfo.fromAssetJson({
    ...record,
    // Six decimals is ~0.1 m: plenty, and keeps the cached JSON small.
    'lat': double.parse(location.latitude.toStringAsFixed(6)),
    'lng': double.parse(location.longitude.toStringAsFixed(6)),
  });
}
