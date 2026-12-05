import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/clock.dart';
import '../../core/formatting.dart';
import '../../core/palette.dart';
import '../../core/router.dart';
import '../../data/carpark_lookup.dart';
import '../../data/data_mall_feed.dart';
import '../../data/reference_snapshots.dart';
import '../../data/low_lot_alerts_background.dart';
import '../../data/saved_carparks_store.dart';
import '../../domain/carpark.dart';
import '../../domain/saved_carpark.dart';
import '../common/live_widgets.dart';

/// The user's saved carparks with live counts, trend and low-lots alerts.
class SavedScreen extends ConsumerWidget {
  const SavedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedCarparksProvider).value;
    final directory = ref.watch(carparksProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('Saved')),
      body: Column(
        children: [
          const LiveFeedStatusBanner(),
          Expanded(
            child: switch ((saved, directory)) {
              (null, _) || (_, null) => const Center(child: CircularProgressIndicator()),
              (final saved?, _) when saved.isEmpty => const _EmptySaved(),
              (final saved?, final directory?) => ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final carpark in saved) ...[
                    _SavedCard(saved: carpark, info: directory[carpark.number]),
                    const SizedBox(height: 12),
                  ],
                  Text(
                    'Alerts are checked in the background about every 15 minutes. '
                    'On iPhone the system decides when checks run, so alerts can be late.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: CarparkPalette.of(context).muted,
                    ),
                  ),
                ],
              ),
            },
          ),
        ],
      ),
    );
  }
}

class _EmptySaved extends StatelessWidget {
  const _EmptySaved();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.bookmark_border, size: 48, color: CarparkPalette.of(context).muted),
          const SizedBox(height: 12),
          Text('No saved carparks yet', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          const Text('Open a carpark and tap Save to keep it here.', textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

class _SavedCard extends ConsumerWidget {
  const _SavedCard({required this.saved, required this.info});

  final SavedCarpark saved;

  /// Null if the carpark has left its source since it was saved, or is a
  /// DataMall carpark and the proxy hasn't answered yet.
  final Carpark? info;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lots = ref.watch(liveLotsProvider);
    final live = lots.availabilityOf(saved.number);
    final trend = lots.carTrendOf(saved.number);
    final stale = live?.isStaleAt(ref.watch(clockProvider)()) ?? false;
    final frozen = ref.watch(frozenCarparksProvider).contains(saved.number);
    final text = Theme.of(context).textTheme;
    final palette = CarparkPalette.of(context);
    final mayStillLoad = ref.watch(
      dataMallFeedProvider.select((feed) => feed.mayStillLoad(saved.number)),
    );
    final address =
        info?.name ?? (mayStillLoad ? 'Loading…' : 'No longer in the carpark list');

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: () => context.push(Routes.carpark(saved.number)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Row(
                children: [
                  CarparkCodeBadge(switch (info) {
                    final info? => badgeLabelOf(info),
                    null => saved.number,
                  }),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          saved.nickname ?? address,
                          style: text.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (saved.nickname != null)
                          Text(
                            address,
                            style: text.bodySmall?.copyWith(color: palette.muted),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        const SizedBox(height: 4),
                        if (trend != null) TrendLine(trend),
                        if (live != null && frozen)
                          Text(
                            'Count unchanged for days, may not be live',
                            style: text.bodySmall?.copyWith(color: palette.low),
                          )
                        else if (live != null)
                          Text(
                            stale
                                ? 'Not updated since ${formatSingaporeClock(live.updatedAt)}'
                                : 'Updated ${formatSingaporeClock(live.updatedAt)}',
                            style: text.bodySmall?.copyWith(
                              color: stale ? palette.low : palette.muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  FreeLotsNumeral(live?.car, fontSize: 40, stale: stale),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Row(
              children: [
                Icon(Icons.notifications_outlined, size: 20, color: palette.muted),
                const SizedBox(width: 8),
                Expanded(child: Text('Alert below ${saved.alertThreshold} free lots')),
                IconButton(
                  tooltip: 'Edit ${saved.nickname ?? saved.number}',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _showEditSheet(context, saved),
                ),
                Semantics(
                  label: 'Low lots alert for ${saved.nickname ?? saved.number}',
                  child: Switch(
                    value: saved.alertEnabled,
                    onChanged: (enabled) => _setAlert(context, ref, enabled),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _setAlert(BuildContext context, WidgetRef ref, bool enabled) async {
    final store = ref.read(savedCarparksProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    await store.replace(saved.copyWith(alertEnabled: enabled));
    if (!enabled) return;
    final allowed = await ref.read(lowLotAlertSchedulerProvider).requestNotificationPermission();
    if (!allowed) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Notifications are off for this app, so alerts can’t be shown'),
        ),
      );
    }
  }
}

Future<void> _showEditSheet(BuildContext context, SavedCarpark saved) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _EditSavedSheet(saved: saved),
    );

/// Nickname, alert threshold and remove.
class _EditSavedSheet extends ConsumerStatefulWidget {
  const _EditSavedSheet({required this.saved});

  final SavedCarpark saved;

  @override
  ConsumerState<_EditSavedSheet> createState() => _EditSavedSheetState();
}

class _EditSavedSheetState extends ConsumerState<_EditSavedSheet> {
  static const _thresholdStep = 5;
  static const _thresholdRange = (minimum: 5, maximum: 200);

  late final _nickname = TextEditingController(text: widget.saved.nickname);
  late var _threshold = widget.saved.alertThreshold;

  @override
  void dispose() {
    _nickname.dispose();
    super.dispose();
  }

  void _changeThreshold(int delta) => setState(
    () => _threshold = (_threshold + delta).clamp(
      _thresholdRange.minimum,
      _thresholdRange.maximum,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final store = ref.read(savedCarparksProvider.notifier);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Edit ${widget.saved.number}', style: text.titleLarge),
          const SizedBox(height: 16),
          TextField(
            controller: _nickname,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Nickname (optional)',
              hintText: 'e.g. Home, Mum’s place',
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: Text('Alert below $_threshold free lots')),
              IconButton.outlined(
                tooltip: 'Lower alert level',
                onPressed: () => _changeThreshold(-_thresholdStep),
                icon: const Icon(Icons.remove),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: 'Raise alert level',
                onPressed: () => _changeThreshold(_thresholdStep),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              TextButton.icon(
                onPressed: () {
                  store.toggleSaved(widget.saved.number);
                  Navigator.pop(context);
                },
                icon: const Icon(Icons.delete_outline),
                label: const Text('Remove'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () {
                  final nickname = _nickname.text.trim();
                  store.replace(
                    widget.saved.copyWith(
                      nickname: () => nickname.isEmpty ? null : nickname,
                      alertThreshold: _threshold,
                    ),
                  );
                  Navigator.pop(context);
                },
                child: const Text('Done'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
