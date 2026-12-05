/// When a feed may fetch again: at most once per [FetchThrottle.minimumInterval],
/// and after a failure 1 interval, then 2, 4, … up to 16 between attempts.
/// Shared by the data.gov.sg live feed and the DataMall feed.
library;

import 'dart:math' as math;

class FetchThrottle {
  FetchThrottle({required this.minimumInterval});

  final Duration minimumInterval;

  /// 1 → 16 intervals.
  static const _maximumBackoffDoublings = 4;

  DateTime? _nextAllowedAt;
  int _consecutiveFailures = 0;

  bool allowsAt(DateTime now) => switch (_nextAllowedAt) {
    final next? => !now.isBefore(next),
    null => true,
  };

  /// Records a success for an attempt started at [startedAt].
  void succeeded(DateTime startedAt) {
    _consecutiveFailures = 0;
    _nextAllowedAt = startedAt.add(minimumInterval);
  }

  /// Records a failure for an attempt started at [startedAt].
  void failed(DateTime startedAt) {
    final doublings = math.min(_consecutiveFailures, _maximumBackoffDoublings);
    _consecutiveFailures++;
    _nextAllowedAt = startedAt.add(minimumInterval * (1 << doublings));
  }
}
