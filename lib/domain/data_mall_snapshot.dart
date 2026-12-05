/// One answer from the app's DataMall proxy: LTA mall/development and URA
/// carparks with their free lots. The format is documented at the top of
/// `proxy/mall_carparks.py`.
library;

import 'package:latlong2/latlong.dart';

import 'carpark.dart';
import 'live_snapshot.dart';
import 'lots.dart';

class DataMallSnapshot {
  const DataMallSnapshot({
    required this.fetchedAt,
    required this.carparks,
    required this.live,
  });

  /// When the proxy read DataMall (UTC). DataMall gives no per-carpark time,
  /// so every reading in [live] carries this time.
  final DateTime fetchedAt;

  /// Keyed by [Carpark.id]. Carparks without a location are left out: the
  /// app can't place them on the map or measure distance to them.
  final Map<String, DataMallCarpark> carparks;

  /// Free lots (no totals), keyed by [Carpark.id]. A carpark whose lots are
  /// all unusable is listed in [carparks] but has no entry here.
  final LiveSnapshot live;

  /// Parses the proxy's JSON body. Rows without an id, a known agency or a
  /// location are dropped, as are unknown lot types and non-integer counts.
  ///
  /// Throws [FormatException] when `fetched_at` or `carparks` is missing.
  static DataMallSnapshot parse(Map<String, dynamic> json) {
    final fetchedAt = switch (json['fetched_at']) {
      final String text => DateTime.tryParse(text)?.toUtc(),
      _ => null,
    };
    final rows = json['carparks'];
    if (fetchedAt == null || rows is! List) {
      throw const FormatException('DataMall proxy: no fetched_at or carparks');
    }

    final carparks = <String, DataMallCarpark>{};
    final availability = <String, LiveAvailability>{};
    for (final row in rows) {
      if (row is! Map) continue;
      final carpark = _carparkOf(row);
      if (carpark == null) continue;
      carparks[carpark.id] = carpark;
      final lots = _lotsOf(row['lots']);
      if (lots.isNotEmpty) {
        availability[carpark.id] = LiveAvailability(
          carparkNumber: carpark.id,
          lots: lots,
          updatedAt: fetchedAt,
        );
      }
    }
    return DataMallSnapshot(
      fetchedAt: fetchedAt,
      carparks: carparks,
      live: LiveSnapshot(takenAt: fetchedAt, availability: availability),
    );
  }

  static DataMallCarpark? _carparkOf(Map<dynamic, dynamic> row) {
    final agency = DataMallAgency.fromCode('${row['agency']}');
    final (id, lat, lng) = (row['id'], row['lat'], row['lng']);
    if (agency == null || id is! String || id.isEmpty || lat is! num || lng is! num) {
      return null;
    }
    return DataMallCarpark(
      agency: agency,
      dataMallId: id,
      name: '${row['name'] ?? ''}'.trim(),
      area: '${row['area'] ?? ''}'.trim(),
      location: LatLng(lat.toDouble(), lng.toDouble()),
    );
  }

  static Map<LotType, LotCount> _lotsOf(Object? raw) => {
    if (raw is Map)
      for (final MapEntry(:key, :value) in raw.entries)
        if (LotType.fromCode('$key') case final type? when value is int)
          type: LotCount.freeOnly(value),
  };
}
