/// One view over both sources, so screens can treat every carpark alike:
/// HDB carparks (data.gov.sg) and DataMall carparks (the proxy).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/carpark.dart';
import '../domain/live_snapshot.dart';
import '../domain/trend.dart';
import 'carpark_directory.dart';
import 'data_mall_feed.dart';
import 'live_feed.dart';

/// Live lots and trends for any carpark, by [Carpark.id].
class LiveLots {
  const LiveLots({required this.hdb, required this.dataMall});

  final LiveFeed hdb;
  final DataMallFeed dataMall;

  LiveAvailability? availabilityOf(String id) =>
      DataMallCarpark.isDataMallId(id)
      ? dataMall.current?.live.availabilityOf(id)
      : hdb.current?.availabilityOf(id);

  /// Over the last 30 minutes, for HDB carparks only: DataMall keeps no past
  /// data.
  Trend? carTrendOf(String id) =>
      DataMallCarpark.isDataMallId(id) ? null : hdb.carTrendOf(id);
}

final liveLotsProvider = Provider<LiveLots>(
  (ref) => LiveLots(
    hdb: ref.watch(liveFeedProvider),
    dataMall: ref.watch(dataMallFeedProvider),
  ),
);

/// Every carpark by id: the HDB ones, then the DataMall ones in the latest
/// proxy answer (none until it arrives).
Map<String, Carpark> allCarparks({
  required Map<String, CarparkInfo> hdb,
  required DataMallFeed dataMall,
}) => {...hdb, ...?dataMall.current?.carparks};

/// [allCarparks] once the HDB directory has loaded; loading or failed while
/// it hasn't. DataMall carparks join without holding up the HDB ones.
final carparksProvider = Provider<AsyncValue<Map<String, Carpark>>>((ref) {
  final dataMall = ref.watch(dataMallFeedProvider);
  return ref
      .watch(carparkDirectoryProvider)
      .whenData((hdb) => allCarparks(hdb: hdb, dataMall: dataMall));
});
