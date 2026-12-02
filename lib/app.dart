import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router.dart';
import 'core/theme.dart';
import 'data/live_feed.dart';
import 'data/low_lot_alerts_background.dart';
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

/// Refreshes the shared live feed every minute while the app is in the
/// foreground, and right away when it returns to the foreground. The feed
/// itself enforces the one-call-a-minute limit, so an early tick is harmless.
class LiveFeedPolling extends ConsumerStatefulWidget {
  const LiveFeedPolling({super.key, required this.child});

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
    unawaited(ref.read(liveFeedProvider.notifier).refresh());
    _timer = Timer.periodic(
      LiveFeedNotifier.minimumInterval,
      (_) => unawaited(ref.read(liveFeedProvider.notifier).refresh()),
    );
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
