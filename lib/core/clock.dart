import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Current time; a seam so tests can control it.
typedef Clock = DateTime Function();

final clockProvider = Provider<Clock>((_) => DateTime.now);
