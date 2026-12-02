import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/data/recent_searches_store.dart';
import 'package:hdb_carpark/data/saved_carparks_store.dart';
import 'package:hdb_carpark/domain/saved_carpark.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  /// A fresh container reads from the same in-memory store, like an app restart.
  ProviderContainer restart() {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    return container;
  }

  test('should_persist_saved_carpark_across_restart', () async {
    final first = restart();
    await first.read(savedCarparksProvider.future);
    await first.read(savedCarparksProvider.notifier).toggleSaved('BE12');

    final second = restart();

    expect(await second.read(savedCarparksProvider.future), [
      const SavedCarpark(number: 'BE12'),
    ]);
  });

  test('should_persist_unsave_across_restart', () async {
    final first = restart();
    await first.read(savedCarparksProvider.future);
    final saved = first.read(savedCarparksProvider.notifier);
    await saved.toggleSaved('BE12');
    await saved.toggleSaved('BE12');

    expect(await restart().read(savedCarparksProvider.future), isEmpty);
  });

  test('should_persist_alert_toggle_and_nickname_across_restart', () async {
    final first = restart();
    await first.read(savedCarparksProvider.future);
    final saved = first.read(savedCarparksProvider.notifier);
    await saved.toggleSaved('BE12');
    await saved.replace(
      const SavedCarpark(number: 'BE12', nickname: 'Home', alertEnabled: true),
    );

    expect(await restart().read(savedCarparksProvider.future), [
      const SavedCarpark(number: 'BE12', nickname: 'Home', alertEnabled: true),
    ]);
  });

  test('should_persist_recent_searches_newest_first', () async {
    final first = restart();
    await first.read(recentSearchesProvider.future);
    final recent = first.read(recentSearchesProvider.notifier);
    await recent.add('bedok north');
    await recent.add('BE1');

    expect(await restart().read(recentSearchesProvider.future), [
      'BE1',
      'bedok north',
    ]);
  });

  test('should_clear_recent_searches', () async {
    final first = restart();
    await first.read(recentSearchesProvider.future);
    await first.read(recentSearchesProvider.notifier).add('bedok');
    await first.read(recentSearchesProvider.notifier).clear();

    expect(await restart().read(recentSearchesProvider.future), isEmpty);
  });
}
