/// The one shared live snapshot every screen reads (the brief's
/// `LiveSnapshotRepository`). It holds the current snapshot plus the snapshot
/// from 30 minutes earlier, for trends.
///
/// Rules this enforces, whatever callers do:
/// - at most one live fetch a minute (each live fetch also fetches the
///   30-minute-ago snapshot, at most one per minute too);
/// - one fetch in flight at a time, so concurrent [LiveFeedNotifier.refresh]
///   calls share it;
/// - after a failure, wait 1 min, then 2, 4, … up to 16 min between attempts,
///   and keep showing the last good snapshot.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/clock.dart';
import '../domain/live_snapshot.dart';
import '../domain/trend.dart';
import 'live_availability_source.dart';

class LiveFeed {
  const LiveFeed({
    this.current,
    this.halfHourAgo,
    this.failure,
    this.fetching = false,
  });

  /// Null until the first successful fetch.
  final LiveSnapshot? current;

  /// The snapshot nearest 30 minutes before [current]; null if unavailable.
  final LiveSnapshot? halfHourAgo;

  /// Why the latest attempt failed; null once a fetch succeeds.
  final LiveFetchFailure? failure;
  final bool fetching;

  /// Change in free car lots at [carparkNumber] over the last 30 minutes;
  /// null when either snapshot lacks a car reading for it.
  Trend? carTrendOf(String carparkNumber) {
    final now = current?.availabilityOf(carparkNumber)?.car;
    if (now == null) return null;
    return Trend.between(
      before: halfHourAgo?.availabilityOf(carparkNumber)?.car,
      now: now,
    );
  }

  LiveFeed copyWith({
    LiveSnapshot? current,
    LiveSnapshot? halfHourAgo,
    LiveFetchFailure? Function()? failure,
    bool? fetching,
  }) => LiveFeed(
    current: current ?? this.current,
    halfHourAgo: halfHourAgo ?? this.halfHourAgo,
    failure: failure == null ? this.failure : failure(),
    fetching: fetching ?? this.fetching,
  );
}

class LiveFeedNotifier extends Notifier<LiveFeed> {
  static const minimumInterval = Duration(minutes: 1);
  static const trendWindow = Duration(minutes: 30);
  static const _maximumBackoffDoublings = 4; // 1 → 16 min

  DateTime? _nextAllowedAt;
  int _consecutiveFailures = 0;
  Future<void>? _inFlight;

  @override
  LiveFeed build() => const LiveFeed();

  /// Fetches a new snapshot unless one was fetched in the last minute, a
  /// backoff is in force, or a fetch is already running. Never throws: a
  /// failure is recorded in [LiveFeed.failure].
  Future<void> refresh() {
    if (_inFlight case final running?) return running;
    final now = ref.read(clockProvider)();
    if (_nextAllowedAt case final next? when now.isBefore(next)) {
      return Future.value();
    }
    return _inFlight = _fetch(now).whenComplete(() => _inFlight = null);
  }

  Future<void> _fetch(DateTime now) async {
    final source = ref.read(liveAvailabilitySourceProvider);
    state = state.copyWith(fetching: true);
    try {
      final current = await source.fetch();
      _consecutiveFailures = 0;
      _nextAllowedAt = now.add(minimumInterval);
      state = state.copyWith(current: current, failure: () => null);
    } on LiveFetchFailure catch (failure) {
      final doublings = math.min(_consecutiveFailures, _maximumBackoffDoublings);
      _consecutiveFailures++;
      _nextAllowedAt = now.add(minimumInterval * (1 << doublings));
      state = state.copyWith(failure: () => failure, fetching: false);
      return;
    }

    try {
      final earlier = await source.fetch(at: now.subtract(trendWindow));
      state = state.copyWith(halfHourAgo: earlier, fetching: false);
    } on LiveFetchFailure {
      // The trend is optional: without it the screens simply show no trend.
      state = state.copyWith(fetching: false);
    }
  }
}

final liveFeedProvider = NotifierProvider<LiveFeedNotifier, LiveFeed>(
  LiveFeedNotifier.new,
);
