/// The shared DataMall snapshot every screen reads. DataMall keeps no past
/// data, so these carparks have no trend.
///
/// Like the data.gov.sg feed: at most one fetch a minute (the proxy only
/// changes once a minute), one fetch in flight at a time, backoff after a
/// failure, and the last good snapshot kept meanwhile.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/clock.dart';
import '../domain/carpark.dart';
import '../domain/data_mall_snapshot.dart';
import 'data_mall_availability_source.dart';
import 'fetch_throttle.dart';
import 'live_availability_source.dart';

class DataMallFeed {
  const DataMallFeed({
    this.configured = true,
    this.current,
    this.failure,
  });

  /// False when the app was built without a proxy URL; nothing is fetched.
  final bool configured;

  /// Null until the first successful fetch.
  final DataMallSnapshot? current;

  /// Why the latest attempt failed; null once a fetch succeeds.
  final LiveFetchFailure? failure;

  /// Whether the first answer is in, one way or the other. Until then, a
  /// DataMall carpark that can't be found may simply not have loaded yet.
  bool get settled => !configured || current != null || failure != null;

  /// Whether [id] is a DataMall carpark that may simply not have loaded yet,
  /// so a screen should wait rather than say it doesn't exist.
  bool mayStillLoad(String id) => DataMallCarpark.isDataMallId(id) && !settled;
}

class DataMallFeedNotifier extends Notifier<DataMallFeed> {
  static const minimumInterval = Duration(minutes: 1);

  final _throttle = FetchThrottle(minimumInterval: minimumInterval);
  Future<void>? _inFlight;

  @override
  DataMallFeed build() => DataMallFeed(
    configured: ref.watch(dataMallAvailabilitySourceProvider) != null,
  );

  /// Fetches a new snapshot unless one was fetched in the last minute, a
  /// backoff is in force, a fetch is already running, or no proxy is
  /// configured. Never throws: a failure is recorded in [DataMallFeed.failure].
  Future<void> refresh() {
    if (_inFlight case final running?) return running;
    final source = ref.read(dataMallAvailabilitySourceProvider);
    final now = ref.read(clockProvider)();
    if (source == null || !_throttle.allowsAt(now)) return Future.value();
    return _inFlight = _fetch(source, now).whenComplete(() => _inFlight = null);
  }

  Future<void> _fetch(DataMallAvailabilitySource source, DateTime now) async {
    try {
      final snapshot = await source.fetch();
      _throttle.succeeded(now);
      if (!ref.mounted) return;
      state = DataMallFeed(current: snapshot);
    } on LiveFetchFailure catch (failure) {
      _throttle.failed(now);
      if (!ref.mounted) return;
      state = DataMallFeed(current: state.current, failure: failure);
    }
  }
}

final dataMallFeedProvider = NotifierProvider<DataMallFeedNotifier, DataMallFeed>(
  DataMallFeedNotifier.new,
);
