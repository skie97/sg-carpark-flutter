import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/data/live_availability_source.dart';
import 'package:hdb_carpark/data/recent_snapshots.dart';
import 'package:hdb_carpark/data/reference_snapshots.dart';
import 'package:hdb_carpark/domain/live_snapshot.dart';

class _FakeSource implements LiveAvailabilitySource {
  final calls = <DateTime?>[];
  bool failing = false;

  @override
  Future<LiveSnapshot> fetch({DateTime? at}) async {
    calls.add(at);
    if (failing) throw const LiveFetchFailure(LiveFetchFailureKind.rateLimited);
    return LiveSnapshot(takenAt: at ?? DateTime.utc(2026), availability: {});
  }
}

void main() {
  late _FakeSource source;
  late ProviderContainer container;
  final now = DateTime.utc(2026, 12, 3, 9);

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

  ReferenceSnapshotsNotifier references() =>
      container.read(referenceSnapshotsProvider.notifier);

  test('should_fetch_a_day_ago_and_a_week_ago', () async {
    await references().load(now);

    expect(source.calls, [
      now.subtract(const Duration(days: 1)),
      now.subtract(const Duration(days: 7)),
    ]);
    final loaded = container.read(referenceSnapshotsProvider)!;
    expect(loaded.dayAgo.takenAt, now.subtract(const Duration(days: 1)));
    expect(loaded.weekAgo.takenAt, now.subtract(const Duration(days: 7)));
  });

  test('should_not_refetch_within_a_day_but_should_after', () async {
    await references().load(now);
    source.calls.clear();

    await references().load(now.add(const Duration(hours: 23)));
    expect(source.calls, isEmpty);

    await references().load(now.add(const Duration(hours: 25)));
    expect(source.calls, hasLength(2));
  });

  test('should_keep_nothing_on_failure_and_try_again_next_time', () async {
    source.failing = true;
    await references().load(now);
    expect(container.read(referenceSnapshotsProvider), isNull);

    source.failing = false;
    await references().load(now.add(const Duration(seconds: 15)));
    expect(container.read(referenceSnapshotsProvider), isNotNull);
  });
}
