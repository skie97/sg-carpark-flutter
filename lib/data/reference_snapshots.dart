/// Snapshots from a day and a week ago, compared with the live one to spot
/// carparks whose counts have stopped changing (see frozen_counts.dart).
///
/// Two calls, fetched once a day and kept in memory. They are spaced like the
/// detail screen's past snapshots, because data.gov.sg allows 6 keyless
/// real-time calls per 10 s.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/frozen_counts.dart';
import '../domain/live_snapshot.dart';
import 'live_availability_source.dart';
import 'live_feed.dart';
import 'recent_snapshots.dart';

/// How long one pair of reference snapshots is used before fetching again.
const referenceRefreshInterval = Duration(days: 1);

class ReferenceSnapshots {
  const ReferenceSnapshots({
    required this.loadedAt,
    required this.dayAgo,
    required this.weekAgo,
  });

  final DateTime loadedAt;
  final LiveSnapshot dayAgo;
  final LiveSnapshot weekAgo;
}

/// Null until both snapshots have loaded.
class ReferenceSnapshotsNotifier extends Notifier<ReferenceSnapshots?> {
  Future<void>? _inFlight;

  @override
  ReferenceSnapshots? build() => null;

  /// Fetches both snapshots unless the current pair is under a day old.
  /// Never throws: on a failure it keeps what it has, and the next call
  /// (the next poll tick) tries again.
  Future<void> load(DateTime now) {
    final loaded = state;
    if (loaded != null && now.difference(loaded.loadedAt) < referenceRefreshInterval) {
      return Future.value();
    }
    return _inFlight ??= _load(now).whenComplete(() => _inFlight = null);
  }

  Future<void> _load(DateTime now) async {
    final source = ref.read(liveAvailabilitySourceProvider);
    try {
      final dayAgo = await source.fetch(at: now.subtract(const Duration(days: 1)));
      await Future<void>.delayed(ref.read(recentSnapshotSpacingProvider));
      final weekAgo = await source.fetch(at: now.subtract(const Duration(days: 7)));
      if (!ref.mounted) return;
      state = ReferenceSnapshots(loadedAt: now, dayAgo: dayAgo, weekAgo: weekAgo);
    } on LiveFetchFailure {
      return;
    }
  }
}

final referenceSnapshotsProvider =
    NotifierProvider<ReferenceSnapshotsNotifier, ReferenceSnapshots?>(
      ReferenceSnapshotsNotifier.new,
    );

/// Carparks whose counts are identical now, 30 minutes ago, a day ago and a
/// week ago: probably not live, whatever their update time says. Empty until
/// all four snapshots are in.
final frozenCarparksProvider = Provider<Set<String>>((ref) {
  final (current, halfHourAgo) = ref.watch(
    liveFeedProvider.select((feed) => (feed.current, feed.halfHourAgo)),
  );
  final references = ref.watch(referenceSnapshotsProvider);
  return frozenCarparks([
    current,
    halfHourAgo,
    references?.dayAgo,
    references?.weekAgo,
  ]);
});
