import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/clock.dart';
import '../../core/formatting.dart';
import '../../core/palette.dart';
import '../../core/router.dart';
import '../../data/carpark_lookup.dart';
import '../../data/data_mall_feed.dart';
import '../../data/live_feed.dart';
import '../../data/recent_snapshots.dart';
import '../../data/reference_snapshots.dart';
import '../../data/saved_carparks_store.dart';
import '../../domain/carpark.dart';
import '../../domain/live_snapshot.dart';
import '../../domain/lot_history.dart';
import '../../domain/lots.dart';
import '../../domain/nearby_alternative.dart';
import '../../domain/trend.dart';
import '../common/live_widgets.dart';

/// Live state and static information for one carpark, HDB or DataMall.
class CarparkDetailScreen extends ConsumerWidget {
  const CarparkDetailScreen({super.key, required this.number});

  /// The [Carpark.id]: an HDB carpark number, or a DataMall id like `LTA-1`.
  final String number;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final directory = ref.watch(carparksProvider);
    final mayStillLoad = ref.watch(
      dataMallFeedProvider.select((feed) => feed.mayStillLoad(number)),
    );
    return switch (directory) {
      AsyncData(value: final carparks) => switch (carparks[number]) {
        final info? => _Detail(info: info, directory: carparks),
        // Opened (e.g. from Saved) before the proxy's first answer.
        null when mayStillLoad => const _Loading(),
        // DataMall ids mean nothing to people, so they aren't shown.
        null when DataMallCarpark.isDataMallId(number) =>
          const _Message('Carpark not found'),
        null => _Message('Carpark $number not found'),
      },
      AsyncError() => const _Message('Couldn’t load the carpark list'),
      _ => const _Loading(),
    };
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: Center(child: Text(text)),
  );
}

class _Detail extends ConsumerStatefulWidget {
  const _Detail({required this.info, required this.directory});

  final Carpark info;
  final Map<String, Carpark> directory;

  @override
  ConsumerState<_Detail> createState() => _DetailState();
}

/// For an HDB carpark, loads the past snapshots for the 15-minute bars while
/// this screen is open: on opening, and again each time the live feed moves
/// on. DataMall keeps no past data, so its carparks have no trend or bars.
class _DetailState extends ConsumerState<_Detail> {
  @override
  void initState() {
    super.initState();
    // load() updates a provider, which Riverpod forbids during build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadRecentSnapshots();
    });
  }

  void _loadRecentSnapshots() {
    if (widget.info is! CarparkInfo) return;
    ref.read(recentSnapshotsProvider.notifier).load(ref.read(clockProvider)());
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      liveFeedProvider.select((f) => f.current?.takenAt),
      (_, _) => _loadRecentSnapshots(),
    );
    final info = widget.info;
    final lots = ref.watch(liveLotsProvider);
    final now = ref.watch(clockProvider)();
    final live = lots.availabilityOf(info.id);
    final trend = lots.carTrendOf(info.id);
    final bars = switch (info) {
      CarparkInfo() => carLotHistory(
        info.number,
        slots: historySlots(now),
        snapshotsBySlot: ref.watch(recentSnapshotsProvider),
        current: lots.hdb.current,
      ),
      DataMallCarpark() => const <LotHistoryBar>[],
    };
    final level = AvailabilityLevel.of(live?.car);
    final needsAlternative =
        trend?.tag == TrendTag.fillingFast ||
        level == AvailabilityLevel.low ||
        level == AvailabilityLevel.full;
    final alternative = needsAlternative
        ? nearbyAlternative(
            target: info,
            candidates: widget.directory.values,
            availabilityOf: lots.availabilityOf,
          )
        : null;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            CarparkCodeBadge(badgeLabelOf(info)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                info.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Show on map',
            icon: const Icon(Icons.map_outlined),
            // go, not push: switches to the Find tab instead of stacking a
            // second map above this screen.
            onPressed: () => context.go(Routes.findCarpark(info.id)),
          ),
          const _RefreshButton(),
        ],
      ),
      body: Column(
        children: [
          const LiveFeedStatusBanner(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _LiveCard(
                  info: info,
                  live: live,
                  now: now,
                  frozen: ref.watch(frozenCarparksProvider).contains(info.id),
                ),
                // DataMall keeps no past data, so its carparks have no trend.
                if (info is CarparkInfo) ...[
                  const SizedBox(height: 12),
                  _TrendCard(trend: trend, hasLive: live != null, bars: bars),
                ],
                if (alternative != null) ...[
                  const SizedBox(height: 12),
                  _AlternativeCard(alternative: alternative),
                ],
                const SizedBox(height: 12),
                _ActionsRow(info: info),
                const SizedBox(height: 12),
                _InfoCard(info: info),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveCard extends StatelessWidget {
  const _LiveCard({
    required this.info,
    required this.live,
    required this.now,
    required this.frozen,
  });

  final Carpark info;
  final LiveAvailability? live;
  final DateTime now;

  /// The counts haven't changed in days (see frozenCarparksProvider).
  final bool frozen;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final palette = CarparkPalette.of(context);
    final car = live?.car;
    final motorcycle = live?.lots[LotType.motorcycle];
    final stale = live?.isStaleAt(now) ?? false;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_placeOf(info), style: text.bodyMedium),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FreeLotsNumeral(car, fontSize: 64, stale: stale || frozen),
                const SizedBox(width: 12),
                if (car != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      switch (car.total) {
                        final total? => 'of $total car lots free',
                        null => 'car lots free',
                      },
                      style: text.titleMedium,
                    ),
                  ),
              ],
            ),
            if (car == null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  live == null ? 'No live data for this carpark' : 'No car lots reported',
                  style: text.bodyMedium?.copyWith(color: palette.muted),
                ),
              ),
            if (car?.freeRatio case final freeRatio?) ...[
              const SizedBox(height: 12),
              _FillBar(freeRatio: freeRatio, level: AvailabilityLevel.of(car)),
            ],
            if (motorcycle != null) ...[
              const SizedBox(height: 12),
              Text(
                switch (motorcycle.total) {
                  final total? => 'Motorcycle: ${motorcycle.available} of $total free',
                  null => 'Motorcycle: ${motorcycle.available} free',
                },
                style: text.bodyMedium,
              ),
            ],
            if (live != null) ...[
              const SizedBox(height: 8),
              Text(
                'Updated ${formatSingaporeClock(live!.updatedAt)}',
                style: text.bodySmall?.copyWith(color: palette.muted),
              ),
            ],
            if (stale)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Icon(Icons.schedule, size: 16, color: palette.low),
                    const SizedBox(width: 4),
                    Text(
                      'Not updated for over 30 min',
                      style: text.bodySmall?.copyWith(color: palette.low),
                    ),
                  ],
                ),
              ),
            if (frozen)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Icon(Icons.sync_problem, size: 16, color: palette.low),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'Count unchanged for days, may not be live',
                        style: text.bodySmall?.copyWith(color: palette.low),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// How full the carpark is: the filled share is taken lots. Only for counts
/// with a total (HDB).
class _FillBar extends StatelessWidget {
  const _FillBar({required this.freeRatio, required this.level});

  final double freeRatio;
  final AvailabilityLevel level;

  @override
  Widget build(BuildContext context) {
    final palette = CarparkPalette.of(context);
    final taken = 1 - freeRatio;
    return Semantics(
      label: '${(taken * 100).round()}% full',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 8,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: palette.forLevel(level).withValues(alpha: 0.18)),
              FractionallySizedBox(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: taken,
                child: ColoredBox(color: palette.forLevel(level)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrendCard extends StatelessWidget {
  const _TrendCard({required this.trend, required this.hasLive, required this.bars});

  final Trend? trend;
  final bool hasLive;
  final List<LotHistoryBar> bars;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final palette = CarparkPalette.of(context);
    final trend = this.trend;
    final (tint, accent) = switch (trend?.tag) {
      TrendTag.fillingFast => (palette.lowTint, palette.low),
      TrendTag.emptying => (palette.plentyTint, palette.plenty),
      _ => (Colors.transparent, palette.muted),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (trend == null)
              Text(
                hasLive ? 'Trend not available yet' : 'No live data',
                style: text.bodyMedium?.copyWith(color: palette.muted),
              )
            else
              Row(
                children: [
                  Text(
                    '${formatLotChange(trend.change)} lots',
                    style: text.headlineSmall?.copyWith(color: accent),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'in 30 min',
                    style: text.bodyMedium?.copyWith(color: palette.muted),
                  ),
                  const SizedBox(width: 12),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: tint,
                      border: Border.all(color: accent),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      child: Text(
                        trend.tag.label,
                        style: text.labelLarge?.copyWith(color: accent),
                      ),
                    ),
                  ),
                ],
              ),
            if (bars.any((b) => b.car != null)) ...[
              const SizedBox(height: 16),
              Text(
                'Past ${historyWindow.inHours} hours',
                style: text.labelLarge?.copyWith(color: palette.muted),
              ),
              const SizedBox(height: 8),
              _LotHistoryBars(bars: bars),
            ],
          ],
        ),
      ),
    );
  }
}

/// Free car lots every 15 minutes over the past 3 hours, then now: one bar each, its height the
/// share of lots free. Only the first and last bars are labelled; tapping a
/// bar shows its reading, and the full series is in the semantics label.
class _LotHistoryBars extends StatelessWidget {
  const _LotHistoryBars({required this.bars});

  final List<LotHistoryBar> bars;

  static const _plotHeight = 48.0;

  String _timeOf(LotHistoryBar bar) =>
      bar.isCurrent ? 'now' : formatSingaporeClock(bar.at);

  /// The tap tooltip, e.g. "50 free lots at 22:00" or "30 free lots now".
  String _readingOf(LotHistoryBar bar) {
    final when = bar.isCurrent ? 'now' : 'at ${formatSingaporeClock(bar.at)}';
    return switch (bar.car) {
      final car? => '${car.available} free lots $when',
      null => 'No reading $when',
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = CarparkPalette.of(context);
    final text = Theme.of(context).textTheme;
    final label = text.bodySmall?.copyWith(color: palette.muted);
    final description = bars
        .map((b) => '${_timeOf(b)} ${b.car?.available ?? 'no reading'}')
        .join(', ');
    return Semantics(
      container: true,
      label:
          'Free car lots every ${historyStep.inMinutes} minutes over the past '
          '${historyWindow.inHours} hours: $description',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: _plotHeight,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, bar) in bars.indexed) ...[
                    if (i > 0) const SizedBox(width: 2),
                    Expanded(
                      child: Tooltip(
                        message: _readingOf(bar),
                        triggerMode: TooltipTriggerMode.tap,
                        // Opaque, so the whole column is the tap target, not
                        // just the (possibly 2 px) bar.
                        child: ColoredBox(
                          color: Colors.transparent,
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: _bar(bar, palette),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Text(_timeOf(bars.first), style: label),
                const Spacer(),
                Text(
                  bars.last.car == null
                      ? _timeOf(bars.last)
                      : '${_timeOf(bars.last)} · ${bars.last.car!.available} free',
                  style: label,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _bar(LotHistoryBar bar, CarparkPalette palette) {
    final car = bar.car;
    if (car == null) {
      // No reading: a baseline stub, so a gap reads as missing, not as zero.
      return Container(height: 2, color: palette.muted.withValues(alpha: 0.4));
    }
    final colour = palette.forLevel(AvailabilityLevel.of(car));
    return Container(
      // At least 2 px, so a full carpark still shows a mark on the baseline.
      // Bars are HDB-only, and HDB counts always have a total.
      height: ((car.freeRatio ?? 0) * _plotHeight).clamp(2, _plotHeight),
      decoration: BoxDecoration(
        color: bar.isCurrent ? colour : colour.withValues(alpha: 0.55),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
      ),
    );
  }
}

class _AlternativeCard extends StatelessWidget {
  const _AlternativeCard({required this.alternative});

  final NearbyAlternative alternative;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final car = alternative.availability.car!;
    return Card(
      color: CarparkPalette.of(context).plentyTint,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push(Routes.carpark(alternative.carpark.id)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Nearby with space', style: text.titleMedium),
              const SizedBox(height: 8),
              Row(
                children: [
                  CarparkCodeBadge(badgeLabelOf(alternative.carpark)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          alternative.carpark.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${car.available} free · '
                          '${formatDistance(alternative.distanceMetres)}',
                          style: text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionsRow extends ConsumerWidget {
  const _ActionsRow({required this.info});

  final Carpark info;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved =
        ref.watch(savedCarparksProvider).value?.any((s) => s.number == info.id) ??
        false;
    return Row(
      children: [
        Expanded(
          child: FilledButton.tonalIcon(
            onPressed: () =>
                ref.read(savedCarparksProvider.notifier).toggleSaved(info.id),
            icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border),
            label: Text(saved ? 'Saved' : 'Save'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _openDirections(context, info.location),
            icon: const Icon(Icons.directions),
            label: const Text('Directions'),
          ),
        ),
      ],
    );
  }

  Future<void> _openDirections(BuildContext context, LatLng destination) async {
    final coordinates = '${destination.latitude},${destination.longitude}';
    final uri = Theme.of(context).platform == TargetPlatform.iOS
        ? Uri.https('maps.apple.com', '/', {'daddr': coordinates})
        : Uri.https('www.google.com', '/maps/dir/', {
            'api': '1',
            'destination': coordinates,
          });
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Couldn’t open a maps app')),
      );
    }
  }
}

/// Asks the shared feed for a new snapshot. The feed still allows only one
/// live call a minute, so an early tap says the data is already current.
class _RefreshButton extends ConsumerWidget {
  const _RefreshButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fetching = ref.watch(liveFeedProvider.select((f) => f.fetching));
    return IconButton(
      tooltip: 'Refresh',
      icon: const Icon(Icons.refresh),
      onPressed: fetching ? null : () => _refresh(context, ref),
    );
  }

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    final before = ref.read(liveFeedProvider).current?.takenAt;
    await ref.read(liveFeedProvider.notifier).refresh();
    if (!context.mounted) return;
    if (ref.read(liveFeedProvider).current?.takenAt == before) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Up to date — live data refreshes every minute')),
      );
    }
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.info});

  final Carpark info;

  @override
  Widget build(BuildContext context) {
    final rows = switch (info) {
      final CarparkInfo info => _hdbRows(info),
      DataMallCarpark(:final agency, :final area) => [
        ('Type', _dataMallKind(agency)),
        if (area.isNotEmpty) ('Area', area),
        ('Source', 'LTA DataMall: free lots only, no totals or past data'),
      ],
    };
    final text = Theme.of(context).textTheme;
    final muted = CarparkPalette.of(context).muted;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('About this carpark', style: text.titleMedium),
            const SizedBox(height: 8),
            for (final (label, value) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 140,
                      child: Text(label, style: text.bodyMedium?.copyWith(color: muted)),
                    ),
                    Expanded(child: Text(value, style: text.bodyMedium)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

List<(String, String)> _hdbRows(CarparkInfo info) => [
  ('Free parking', info.freeParking),
  ('Night parking', info.nightParking),
  (
    'Gantry height',
    info.gantryHeightMetres == null ? 'None stated' : '${info.gantryHeightMetres} m',
  ),
  ('Type', _sentenceCase(info.carparkType)),
  ('Parking system', _sentenceCase(info.parkingSystem)),
  ('Short-term parking', info.shortTermParking),
  if (info.decks case final decks? when decks > 0) ('Decks', '$decks'),
];

String _dataMallKind(DataMallAgency agency) => switch (agency) {
  DataMallAgency.lta => 'Mall or development',
  DataMallAgency.ura => 'URA carpark',
};

/// The line under the title: the HDB address, or a DataMall carpark's kind
/// and area (`Mall or development · Marina`).
String _placeOf(Carpark carpark) => switch (carpark) {
  CarparkInfo(:final address) => address,
  DataMallCarpark(:final agency, :final area) =>
    [_dataMallKind(agency), if (area.isNotEmpty) area].join(' · '),
};

/// `MULTI-STOREY CAR PARK` → `Multi-storey car park`.
String _sentenceCase(String text) => text.isEmpty
    ? text
    : text[0].toUpperCase() + text.substring(1).toLowerCase();
