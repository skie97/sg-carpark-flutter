import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/data/live_availability_source.dart';
import 'package:hdb_carpark/data/recent_snapshots.dart';
import 'package:hdb_carpark/domain/live_snapshot.dart';
import 'package:hdb_carpark/domain/lot_history.dart';

class _FakeSource implements LiveAvailabilitySource {
  final calls = <DateTime?>[];
  final failAt = <DateTime, LiveFetchFailure>{};
  Completer<void>? gate;

  @override
  Future<LiveSnapshot> fetch({DateTime? at}) async {
    calls.add(at);
    await gate?.future;
    if (failAt[at] case final failure?) throw failure;
    return LiveSnapshot(takenAt: at ?? DateTime.utc(2026), availability: {});
  }
}

void main() {
  late _FakeSource source;
  late ProviderContainer container;
  final now = DateTime.utc(2026, 12, 2, 14, 11, 36);

  setUp(() {
    source = _FakeSource();
    container = ProviderContainer(
      overrides: [
        liveAvailabilitySourceProvider.overrideWithValue(source),
        recentSnapshotSpacingProvider.overrideWithValue(Duration.zero),
      ],
    );
    addTearDown(container.dispose);
  });

  RecentSnapshotsNotifier recent() =>
      container.read(recentSnapshotsProvider.notifier);
  Map<DateTime, LiveSnapshot> state() => container.read(recentSnapshotsProvider);

  test('should_fetch_each_history_slot_once_newest_first', () async {
    await recent().load(now);

    expect(source.calls, historySlots(now).reversed);
    expect(state().keys, unorderedEquals(historySlots(now)));
  });

  test('should_not_refetch_cached_slots_on_a_second_load', () async {
    await recent().load(now);
    source.calls.clear();

    await recent().load(now.add(const Duration(minutes: 3)));
    expect(source.calls, isEmpty);

    await recent().load(now.add(const Duration(minutes: 5)));
    expect(source.calls, [DateTime.utc(2026, 12, 2, 14, 15)]);
    expect(
      state().keys,
      unorderedEquals(historySlots(now.add(const Duration(minutes: 5)))),
    );
  });

  test('should_drop_slots_that_left_the_window', () async {
    await recent().load(now);
    await recent().load(now.add(const Duration(minutes: 10)));

    expect(
      state().keys,
      unorderedEquals(historySlots(now.add(const Duration(minutes: 10)))),
    );
  });

  test('should_stop_fetching_after_a_failure_and_keep_the_newest_slots', () async {
    final newestFirst = historySlots(now).reversed.toList();
    source.failAt[newestFirst[2]] = const LiveFetchFailure(
      LiveFetchFailureKind.rateLimited,
    );

    await recent().load(now);

    expect(source.calls, newestFirst.take(3));
    expect(state().keys, unorderedEquals(newestFirst.take(2)));
  });

  test('should_share_one_load_between_concurrent_callers', () async {
    source.gate = Completer<void>();
    final first = recent().load(now);
    final second = recent().load(now);
    source.gate!.complete();
    await Future.wait([first, second]);

    expect(source.calls, historySlots(now).reversed);
  });
}
