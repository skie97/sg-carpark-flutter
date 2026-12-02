/// The user's saved carparks, persisted in shared preferences.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/saved_carpark.dart';
import 'preferences.dart';

/// Preference key; also read by the background alert check.
const savedCarparksKey = 'saved_carparks';

class SavedCarparksNotifier extends AsyncNotifier<List<SavedCarpark>> {
  @override
  Future<List<SavedCarpark>> build() async => SavedCarpark.decodeList(
    await ref.read(preferencesProvider).getString(savedCarparksKey),
  );

  /// Saves [number] if not saved, otherwise removes it (with its alert).
  Future<void> toggleSaved(String number) async {
    final current = await future;
    final isSaved = current.any((s) => s.number == number);
    await _store(
      isSaved
          ? [for (final s in current) if (s.number != number) s]
          : [...current, SavedCarpark(number: number)],
    );
  }

  /// Replaces the saved entry with the same number (nickname, alert settings).
  /// Does nothing if that carpark is not saved.
  Future<void> replace(SavedCarpark updated) async {
    final current = await future;
    await _store([
      for (final s in current) s.number == updated.number ? updated : s,
    ]);
  }

  Future<void> _store(List<SavedCarpark> saved) async {
    state = AsyncData(saved);
    await ref
        .read(preferencesProvider)
        .setString(savedCarparksKey, SavedCarpark.encodeList(saved));
  }
}

final savedCarparksProvider =
    AsyncNotifierProvider<SavedCarparksNotifier, List<SavedCarpark>>(
      SavedCarparksNotifier.new,
    );
