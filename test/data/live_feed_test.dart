import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/core/clock.dart';
import 'package:hdb_carpark/data/live_availability_source.dart';
import 'package:hdb_carpark/data/live_feed.dart';
import 'package:hdb_carpark/domain/live_snapshot.dart';
import 'package:hdb_carpark/domain/lots.dart';
import 'package:hdb_carpark/domain/trend.dart';

class _FakeSource implements LiveAvailabilitySource {
  final calls = <DateTime?>[];
  Object? failNextWith;
  Object? failSnapshotsAtWith;
  Completer<void>? gate;

  @override
  Future<LiveSnapshot> fetch({DateTime? at}) async {
    calls.add(at);
    await gate?.future;
    if (at == null && failNextWith != null) {
      final failure = failNextWith!;
      failNextWith = null;
      throw failure;
    }
    if (at != null && failSnapshotsAtWith != null) throw failSnapshotsAtWith!;
    return LiveSnapshot(takenAt: at ?? DateTime.utc(2026), availability: {});
  }

  int get liveCalls => calls.where((at) => at == null).length;
}

void main() {
  late _FakeSource source;
  late DateTime now;
  late ProviderContainer container;

  setUp(() {
    source = _FakeSource();
    now = DateTime.utc(2026, 12, 2, 12);
    container = ProviderContainer(
      overrides: [
        liveAvailabilitySourceProvider.overrideWithValue(source),
        clockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);
  });

  LiveFeedNotifier feed() => container.read(liveFeedProvider.notifier);
  LiveFeed state() => container.read(liveFeedProvider);

  test('should_fetch_current_and_half_hour_ago_snapshots', () async {
    await feed().refresh();

    expect(source.calls, [null, now.subtract(const Duration(minutes: 30))]);
    expect(state().current, isNotNull);
    expect(state().halfHourAgo, isNotNull);
    expect(state().failure, isNull);
  });

  test('should_not_fetch_again_within_one_minute', () async {
    await feed().refresh();
    now = now.add(const Duration(seconds: 59));

    await feed().refresh();

    expect(source.liveCalls, 1);
  });

  test('should_fetch_again_after_one_minute', () async {
    await feed().refresh();
    now = now.add(const Duration(minutes: 1));

    await feed().refresh();

    expect(source.liveCalls, 2);
  });

  test('should_fetch_once_when_refresh_called_concurrently', () async {
    source.gate = Completer<void>();

    final first = feed().refresh();
    final second = feed().refresh();
    source.gate!.complete();
    await Future.wait([first, second]);

    expect(source.liveCalls, 1);
  });

  test('should_keep_last_snapshot_when_rate_limited', () async {
    await feed().refresh();
    final lastGood = state().current;
    now = now.add(const Duration(minutes: 1));
    source.failNextWith = const LiveFetchFailure(LiveFetchFailureKind.rateLimited);

    await feed().refresh();

    expect(state().current, same(lastGood));
    expect(state().failure!.kind, LiveFetchFailureKind.rateLimited);
  });

  test('should_back_off_doubling_after_repeated_rate_limits', () async {
    source.failNextWith = const LiveFetchFailure(LiveFetchFailureKind.rateLimited);
    await feed().refresh(); // fails, backoff 1 min

    now = now.add(const Duration(seconds: 59));
    await feed().refresh();
    expect(source.liveCalls, 1);

    now = now.add(const Duration(seconds: 1));
    source.failNextWith = const LiveFetchFailure(LiveFetchFailureKind.rateLimited);
    await feed().refresh(); // fails again, backoff 2 min
    expect(source.liveCalls, 2);

    now = now.add(const Duration(seconds: 119));
    await feed().refresh();
    expect(source.liveCalls, 2);

    now = now.add(const Duration(seconds: 1));
    await feed().refresh();
    expect(source.liveCalls, 3);
    expect(state().failure, isNull);
  });

  test('should_give_car_trend_between_half_hour_ago_and_now', () {
    LiveSnapshot snapshotWith(int available) => LiveSnapshot(
      takenAt: now,
      availability: {
        'BE12': LiveAvailability(
          carparkNumber: 'BE12',
          lots: {LotType.car: LotCount(available: available, total: 100)},
          updatedAt: now,
        ),
      },
    );
    final feed = LiveFeed(
      current: snapshotWith(70),
      halfHourAgo: snapshotWith(90),
    );

    expect(feed.carTrendOf('BE12')!.change, -20);
    expect(feed.carTrendOf('BE12')!.tag, TrendTag.fillingFast);
    expect(feed.carTrendOf('NOPE'), isNull);
    expect(LiveFeed(current: snapshotWith(70)).carTrendOf('BE12'), isNull);
  });

  test('should_keep_current_when_half_hour_ago_fetch_fails', () async {
    source.failSnapshotsAtWith = const LiveFetchFailure(LiveFetchFailureKind.network);

    await feed().refresh();

    expect(state().current, isNotNull);
    expect(state().halfHourAgo, isNull);
    expect(state().failure, isNull);
  });
}
