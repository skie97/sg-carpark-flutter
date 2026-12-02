/// Recent search queries, newest first, persisted in shared preferences.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/recent_searches.dart';
import 'preferences.dart';

const _recentSearchesKey = 'recent_searches';

class RecentSearchesNotifier extends AsyncNotifier<List<String>> {
  @override
  Future<List<String>> build() async =>
      await ref.read(preferencesProvider).getStringList(_recentSearchesKey) ??
      const [];

  Future<void> add(String query) async =>
      _store(addRecentSearch(await future, query));

  Future<void> clear() => _store(const []);

  Future<void> _store(List<String> recent) async {
    state = AsyncData(recent);
    await ref.read(preferencesProvider).setStringList(_recentSearchesKey, recent);
  }
}

final recentSearchesProvider =
    AsyncNotifierProvider<RecentSearchesNotifier, List<String>>(
      RecentSearchesNotifier.new,
    );
