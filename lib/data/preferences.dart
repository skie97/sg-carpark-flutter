import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App preferences. [SharedPreferencesAsync] (no in-memory cache) because the
/// background alert check runs in a separate isolate and must see the UI's
/// latest writes, and vice versa.
final preferencesProvider = Provider<SharedPreferencesAsync>(
  (_) => SharedPreferencesAsync(),
);
