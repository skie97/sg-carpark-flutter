import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/clock.dart';
import 'core/router.dart';
import 'core/theme.dart';
import 'data/data_mall_feed.dart';
import 'data/live_feed.dart';
import 'data/low_lot_alerts_background.dart';
import 'data/reference_snapshots.dart';
import 'data/saved_carparks_store.dart';

class CarparkApp extends ConsumerWidget {
  const CarparkApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keep the background alert check scheduled only while an alert is on.
    ref.listen(savedCarparksProvider, (previous, next) {
      final anyEnabled = next.value?.any((s) => s.alertEnabled);
      if (anyEnabled == null) return;
      if (anyEnabled != previous?.value?.any((s) => s.alertEnabled)) {
        unawaited(
          ref.read(lowLotAlertSchedulerProvider).sync(anyAlertEnabled: anyEnabled),
        );
      }
    });

    return MaterialApp.router(
      title: 'HDB Carparks',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      routerConfig: ref.watch(routerProvider),
      builder: (_, child) => LiveFeedPolling(child: child!),
    );
  }
}

/// Keeps the shared live feeds (data.gov.sg and the DataMall proxy) fresh
/// while the app is in the foreground, and refreshes right away when it
/// returns. Each feed enforces its own one-call-a-minute limit; this only
/// offers them chances.
class LiveFeedPolling extends ConsumerStatefulWidget {
  const LiveFeedPolling({super.key, required this.child});

  /// Well under the feed's one-minute window. A 60 s timer raced the window:
  /// ticks landing a few ms early were refused, so fetches came every 2 min.
  /// With 15 s ticks a fetch happens 60–75 s apart; extra ticks are no-ops.
  static const tick = Duration(seconds: 15);

  final Widget child;

  @override
  ConsumerState<LiveFeedPolling> createState() => _LiveFeedPollingState();
}

class _LiveFeedPollingState extends ConsumerState<LiveFeedPolling> {
  Timer? _timer;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _start, onHide: _stop);
    // refresh() updates the feed synchronously, which Riverpod forbids
    // while the tree is building, so start after the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start();
    });
  }

  void _start() {
    _stop();
    _poll();
    _timer = Timer.periodic(LiveFeedPolling.tick, (_) => _poll());
  }

  void _poll() {
    unawaited(ref.read(liveFeedProvider.notifier).refresh());
    unawaited(ref.read(dataMallFeedProvider.notifier).refresh());
    // Only once a live snapshot is in, so the two reference calls land a
    // tick after the live pair rather than in the same 10 s rate window.
    // load() is a no-op while the day's pair is fresh.
    if (ref.read(liveFeedProvider).current != null) {
      unawaited(
        ref.read(referenceSnapshotsProvider.notifier).load(ref.read(clockProvider)()),
      );
    }
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _stop();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
