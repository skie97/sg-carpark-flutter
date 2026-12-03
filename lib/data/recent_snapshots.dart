/// Past snapshots for the detail screen's 15-minute bars, fetched lazily (only
/// when a detail screen asks) and kept in memory keyed by slot time. One
/// snapshot covers every carpark, so opening another carpark costs nothing.
///
/// Requests are spaced out and stop at the first failure: data.gov.sg allows
/// 6 keyless real-time calls per 10 s, shared with the live feed's 2 a minute.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/live_snapshot.dart';
import '../domain/lot_history.dart';
import 'live_availability_source.dart';

/// Pause between past-snapshot requests; a seam so tests run instantly.
final recentSnapshotSpacingProvider = Provider<Duration>(
  (_) => const Duration(seconds: 2),
);

class RecentSnapshotsNotifier extends Notifier<Map<DateTime, LiveSnapshot>> {
  Future<void>? _inFlight;

  @override
  Map<DateTime, LiveSnapshot> build() => const {};

  /// Fetches the snapshots for [historySlots] of [now] that aren't cached,
  /// newest first so the bars nearest "now" fill in first and survive a
  /// failure, and drops ones that have left the window. Never throws: on a failure it
  /// keeps what it has, and the next call tries the missing slots again.
  Future<void> load(DateTime now) =>
      _inFlight ??= _load(now).whenComplete(() => _inFlight = null);

  Future<void> _load(DateTime now) async {
    final slots = historySlots(now);
    state = {
      for (final slot in slots) slot: ?state[slot],
    };
    final source = ref.read(liveAvailabilitySourceProvider);
    final spacing = ref.read(recentSnapshotSpacingProvider);
    var first = true;
    for (final slot in slots.reversed) {
      if (state.containsKey(slot)) continue;
      if (!first) await Future<void>.delayed(spacing);
      first = false;
      try {
        final snapshot = await source.fetch(at: slot);
        if (!ref.mounted) return;
        state = {...state, slot: snapshot};
      } on LiveFetchFailure {
        return;
      }
    }
  }
}

final recentSnapshotsProvider =
    NotifierProvider<RecentSnapshotsNotifier, Map<DateTime, LiveSnapshot>>(
      RecentSnapshotsNotifier.new,
    );
