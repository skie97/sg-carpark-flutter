import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/core/clock.dart';
import 'package:hdb_carpark/data/data_mall_availability_source.dart';
import 'package:hdb_carpark/data/data_mall_feed.dart';
import 'package:hdb_carpark/data/live_availability_source.dart';
import 'package:hdb_carpark/domain/data_mall_snapshot.dart';
import 'package:hdb_carpark/domain/live_snapshot.dart';
import 'package:hdb_carpark/domain/lots.dart';

import '../domain/carpark_fixtures.dart';

/// Answers with Suntec at [freeLots], timed at the test clock.
class _FakeSource implements DataMallAvailabilitySource {
  _FakeSource(this.clock);

  final DateTime Function() clock;
  int freeLots = 100;
  int calls = 0;
  LiveFetchFailure? failNextWith;

  @override
  Future<DataMallSnapshot> fetch() async {
    calls++;
    if (failNextWith case final failure?) {
      failNextWith = null;
      throw failure;
    }
    final suntec = dataMallCarpark('1');
    final now = clock();
    return DataMallSnapshot(
      fetchedAt: now,
      carparks: {suntec.id: suntec},
      live: LiveSnapshot(
        takenAt: now,
        availability: {
          suntec.id: LiveAvailability(
            carparkNumber: suntec.id,
            lots: {LotType.car: LotCount.freeOnly(freeLots)},
            updatedAt: now,
          ),
        },
      ),
    );
  }
}

void main() {
  late DateTime now;
  late _FakeSource source;

  ProviderContainer containerWith(DataMallAvailabilitySource? source) {
    final container = ProviderContainer(
      overrides: [
        dataMallAvailabilitySourceProvider.overrideWithValue(source),
        clockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  setUp(() {
    now = DateTime.utc(2026, 12, 5, 9);
    source = _FakeSource(() => now);
  });

  test('should_do_nothing_and_count_as_settled_when_no_proxy_is_configured', () async {
    final container = containerWith(null);

    await container.read(dataMallFeedProvider.notifier).refresh();

    final feed = container.read(dataMallFeedProvider);
    expect(feed.configured, isFalse);
    expect(feed.current, isNull);
    expect(feed.settled, isTrue);
  });

  test('should_be_unsettled_until_the_first_answer', () async {
    final container = containerWith(source);
    expect(container.read(dataMallFeedProvider).settled, isFalse);

    await container.read(dataMallFeedProvider.notifier).refresh();

    expect(container.read(dataMallFeedProvider).current!.carparks.keys, ['LTA-1']);
    expect(container.read(dataMallFeedProvider).settled, isTrue);
  });

  test('should_say_a_datamall_carpark_may_still_load_until_the_first_answer', () async {
    final container = containerWith(source);
    final before = container.read(dataMallFeedProvider);
    expect(before.mayStillLoad('LTA-1'), isTrue);
    expect(before.mayStillLoad('BE12'), isFalse);

    await container.read(dataMallFeedProvider.notifier).refresh();

    expect(container.read(dataMallFeedProvider).mayStillLoad('LTA-9'), isFalse);
  });

  test('should_fetch_at_most_once_a_minute', () async {
    final container = containerWith(source);
    final feed = container.read(dataMallFeedProvider.notifier);

    await feed.refresh();
    now = now.add(const Duration(seconds: 59));
    await feed.refresh();
    expect(source.calls, 1);

    now = now.add(const Duration(seconds: 1));
    await feed.refresh();
    expect(source.calls, 2);
  });

  test('should_keep_the_last_snapshot_and_back_off_after_a_failure', () async {
    final container = containerWith(source);
    final feed = container.read(dataMallFeedProvider.notifier);
    await feed.refresh();
    final lastGood = container.read(dataMallFeedProvider).current;

    now = now.add(const Duration(minutes: 1));
    source.failNextWith = const LiveFetchFailure(LiveFetchFailureKind.network);
    await feed.refresh();
    expect(container.read(dataMallFeedProvider).current, same(lastGood));
    expect(container.read(dataMallFeedProvider).failure!.kind, LiveFetchFailureKind.network);

    now = now.add(const Duration(seconds: 59));
    await feed.refresh();
    expect(source.calls, 2);

    now = now.add(const Duration(seconds: 1));
    await feed.refresh();
    expect(source.calls, 3);
    expect(container.read(dataMallFeedProvider).failure, isNull);
  });
}
