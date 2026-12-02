import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/core/clock.dart';
import 'package:hdb_carpark/data/carpark_directory.dart';
import 'package:hdb_carpark/data/carpark_information_source.dart';
import 'package:hdb_carpark/domain/carpark_info.dart';

import '../domain/carpark_fixtures.dart';

class _FakeCache implements CarparkDirectoryCache {
  CachedCarparks? stored;
  int writes = 0;

  @override
  Future<CachedCarparks?> read() async => stored;

  @override
  Future<void> write(CachedCarparks carparks) async {
    writes++;
    stored = carparks;
  }
}

class _FakeInformationSource implements CarparkInformationSource {
  _FakeInformationSource(this.carparks);

  List<CarparkInfo> carparks;
  Object? failWith;
  int calls = 0;

  @override
  Future<List<CarparkInfo>> fetchAll() async {
    calls++;
    if (failWith case final failure?) throw failure;
    return carparks;
  }
}

void main() {
  final now = DateTime.utc(2026, 12, 2, 14);
  final bundled = [carpark('A1'), carpark('A2')];
  final fetched = [carpark('A1'), carpark('A2'), carpark('A3')];
  late _FakeCache cache;
  late _FakeInformationSource source;
  late ProviderContainer container;

  setUp(() {
    cache = _FakeCache();
    source = _FakeInformationSource(fetched);
    container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(() => now),
        bundledCarparksProvider.overrideWith((_) async => bundled),
        carparkDirectoryCacheProvider.overrideWithValue(cache),
        carparkInformationSourceProvider.overrideWithValue(source),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<Map<String, CarparkInfo>> directory() =>
      container.read(carparkDirectoryProvider.future);

  Future<void> settle() => container
      .read(carparkDirectoryProvider.notifier)
      .refreshing;

  test('should_start_from_bundled_carparks_then_refresh_and_cache_when_nothing_cached', () async {
    expect((await directory()).keys, ['A1', 'A2']);

    await settle();

    expect(source.calls, 1);
    expect((await directory()).keys, ['A1', 'A2', 'A3']);
    expect(cache.stored?.fetchedAt, now);
    expect(cache.stored?.carparks, fetched);
  });

  test('should_use_cached_carparks_without_refreshing_when_under_a_week_old', () async {
    cache.stored = CachedCarparks(
      fetchedAt: now.subtract(const Duration(days: 6)),
      carparks: [carpark('B1')],
    );

    expect((await directory()).keys, ['B1']);
    await settle();

    expect(source.calls, 0);
  });

  test('should_refresh_cached_carparks_a_week_after_they_were_fetched', () async {
    cache.stored = CachedCarparks(
      fetchedAt: now.subtract(const Duration(days: 7)),
      carparks: [carpark('B1')],
    );

    expect((await directory()).keys, ['B1']);
    await settle();

    expect(source.calls, 1);
    expect((await directory()).keys, ['A1', 'A2', 'A3']);
  });

  test('should_keep_current_carparks_when_refresh_fails', () async {
    source.failWith = const CarparkInformationFailure('HTTP 429');

    expect((await directory()).keys, ['A1', 'A2']);
    await settle();

    expect((await directory()).keys, ['A1', 'A2']);
    expect(cache.writes, 0);
  });

  test('should_ignore_an_empty_refresh', () async {
    source.carparks = [];

    await directory();
    await settle();

    expect((await directory()).keys, ['A1', 'A2']);
    expect(cache.writes, 0);
  });

  group('isDirectoryRefreshDue', () {
    test('should_be_due_when_never_fetched', () {
      expect(isDirectoryRefreshDue(fetchedAt: null, now: now), isTrue);
    });

    test('should_not_be_due_within_a_week', () {
      expect(
        isDirectoryRefreshDue(
          fetchedAt: now.subtract(const Duration(days: 6, hours: 23)),
          now: now,
        ),
        isFalse,
      );
    });
  });
}
