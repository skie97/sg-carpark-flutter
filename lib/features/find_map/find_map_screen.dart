import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_cluster/flutter_map_marker_cluster.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/clock.dart';
import '../../core/palette.dart';
import '../../core/router.dart';
import '../../core/theme.dart';
import '../../data/carpark_lookup.dart';
import '../../data/reference_snapshots.dart';
import '../../data/user_location.dart';
import '../../domain/carpark.dart';
import '../../domain/lots.dart';
import '../common/carpark_row.dart';
import '../common/live_widgets.dart';
import 'find_filters.dart';
import 'user_glide.dart';

/// Keeps the camera over Singapore.
final _singaporeBounds = LatLngBounds(
  const LatLng(1.15, 103.55),
  const LatLng(1.50, 104.10),
);

/// OneMap (Singapore Land Authority) basemap: free, no key, zoom 11–19,
/// Singapore only. Its terms require the OneMap logo and attribution.
/// Night is OneMap's dark style, used in dark mode.
String _oneMapTiles(Brightness brightness) =>
    'https://www.onemap.gov.sg/maps/tiles/'
    '${brightness == Brightness.dark ? 'Night' : 'Default'}/{z}/{x}/{y}.png';

/// The nearest-carparks sheet lists this many.
const _nearestCount = 20;

/// Map of carpark pins coloured by free lots, filter chips, and a sheet of
/// the nearest carparks.
///
/// The map shows at once (central Singapore) and moves to the user when their
/// location arrives, so a slow first fix never blocks it.
///
/// With a [focus] carpark (opened from its detail screen) the map centres on
/// it instead, marks its pin, and lists its neighbours by distance from it.
class FindMapScreen extends ConsumerStatefulWidget {
  const FindMapScreen({super.key, this.focus});

  /// [Carpark.id] to centre on; an unknown id is ignored.
  final String? focus;

  @override
  ConsumerState<FindMapScreen> createState() => _FindMapState();
}

class _FindMapState extends ConsumerState<FindMapScreen>
    with SingleTickerProviderStateMixin {
  static const _locatedZoom = 16.0;

  /// Past `disableClusteringAtZoom`, so every neighbour shows its own pin.
  static const _focusedZoom = 17.0;

  final _map = MapController();
  var _mapReady = false;

  /// The focus carpark the camera last moved to, so it moves once per focus
  /// and the user can pan away afterwards.
  String? _centredOn;

  /// Whether the camera follows the user as they move. Off once they pan the
  /// map themselves; back on with My location or on leaving a chosen carpark.
  var _following = true;

  /// Where the user's dot is drawn: glides from fix to fix. Distances and the
  /// nearest list use the latest fix itself, so they don't rebuild per frame.
  late final _glide = UserGlide(vsync: this);

  @override
  void initState() {
    super.initState();
    _glide.shown.addListener(_followGlide);
  }

  /// Keeps the camera on the gliding dot while following, at the user's zoom.
  void _followGlide() {
    final point = _glide.shown.value;
    if (point == null || !_following || !_mapReady) return;
    // Moving must not pull the map away from a chosen carpark.
    if (_focusedIn(ref.read(carparksProvider).value) != null) return;
    _map.move(point, _map.camera.zoom);
  }

  @override
  void didUpdateWidget(FindMapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focus == widget.focus) return;
    _centredOn = null;
    if (widget.focus == null) {
      // Back to "nearest to me": the map can't move mid-build, so after it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _followUser();
      });
    }
  }

  /// Turns following on and centres on the user, if known.
  void _followUser() {
    _following = true;
    final point =
        _glide.shown.value ?? ref.read(userLocationProvider).value?.pointIfKnown;
    if (_mapReady && point != null) _map.move(point, _locatedZoom);
  }

  Carpark? _focusedIn(Map<String, Carpark>? carparks) => switch (widget.focus) {
    final id? => carparks?[id],
    null => null,
  };

  void _centreOn(Carpark carpark) {
    if (!_mapReady || _centredOn == carpark.id) return;
    _centredOn = carpark.id;
    _map.move(carpark.location, _focusedZoom);
  }

  @override
  void dispose() {
    _glide.shown.removeListener(_followGlide);
    _glide.dispose();
    _map.dispose();
    super.dispose();
  }

  /// Centres on the user once the map can move. Covers a location that
  /// arrives after the first build but before the map is ready.
  void _onMapReady() {
    _mapReady = true;
    if (_focusedIn(ref.read(carparksProvider).value) case final focused?) {
      _centreOn(focused);
      return;
    }
    final point = ref.read(userLocationProvider).value?.pointIfKnown;
    if (point != null) _map.move(point, _locatedZoom);
  }

  @override
  Widget build(BuildContext context) {
    final directory = ref.watch(carparksProvider).value;
    final focused = _focusedIn(directory);
    if (focused != null && _mapReady && _centredOn != focused.id) {
      // The carpark list arrived after the map was ready.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _centreOn(focused);
      });
    }

    ref.listen(userLocationProvider, (previous, next) {
      final point = next.value?.pointIfKnown;
      final previousPoint = previous?.value?.pointIfKnown;
      if (point == null || point == previousPoint) return;
      // The first fix zooms in to the user; later ones keep the user's zoom.
      // The camera itself follows the glide (_followGlide).
      final focused = _focusedIn(ref.read(carparksProvider).value);
      if (previousPoint == null && _following && _mapReady && focused == null) {
        _map.move(point, _locatedZoom);
      }
      _glide.moveTo(point, from: previousPoint);
    });

    final location = ref.watch(userLocationProvider).value;
    final userPoint = location?.pointIfKnown;
    final filters = ref.watch(findFiltersProvider);
    final lots = ref.watch(liveLotsProvider);
    final now = ref.watch(clockProvider)();
    final frozen = ref.watch(frozenCarparksProvider);
    final carparks = directory?.values ?? const <Carpark>[];
    // The focused carpark gets its own layer, whatever the filters say.
    final visible = [
      for (final carpark in carparks)
        if (carpark.id != focused?.id &&
            filters.matches(carpark, lots.availabilityOf(carpark.id)))
          carpark,
    ];
    final sheetTitle = switch (location) {
      null => 'Finding your location…',
      Located() => 'Nearest carparks',
      LocationUnavailable(:final problem) =>
        '${switch (problem) {
          LocationProblem.servicesOff => 'Location is off',
          LocationProblem.notAllowed => 'Location not allowed',
          LocationProblem.noFix => 'Can’t find you yet',
        }} — near central Singapore',
    };

    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: focused?.location ?? userPoint ?? singaporeCentre,
              initialZoom: focused != null
                  ? _focusedZoom
                  : (userPoint == null ? 12 : _locatedZoom),
              minZoom: 11,
              maxZoom: 19,
              cameraConstraint: CameraConstraint.containCenter(bounds: _singaporeBounds),
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onMapReady: _onMapReady,
              onPositionChanged: (_, hasGesture) {
                if (hasGesture) _following = false;
              },
            ),
            children: [
              TileLayer(
                urlTemplate: _oneMapTiles(Theme.of(context).brightness),
                userAgentPackageName: 'sg.hdbcarpark.hdb_carpark',
              ),
              MarkerClusterLayerWidget(
                options: MarkerClusterLayerOptions(
                  markers: [
                    for (final carpark in visible)
                      _pinFor(carpark, lots, filters, now, frozen: frozen),
                  ],
                  size: const Size(44, 44),
                  maxClusterRadius: 60,
                  disableClusteringAtZoom: 16,
                  builder: (_, markers) => _ClusterBubble(count: markers.length),
                ),
              ),
              // Rebuilt per glide frame on its own, not with the whole map.
              ValueListenableBuilder<LatLng?>(
                valueListenable: _glide.shown,
                builder: (_, glided, _) => switch (glided ?? userPoint) {
                  final point? => MarkerLayer(
                    markers: [
                      Marker(
                        point: point,
                        width: 22,
                        height: 22,
                        child: const _UserDot(),
                      ),
                    ],
                  ),
                  null => const SizedBox.shrink(),
                },
              ),
              if (focused != null)
                MarkerLayer(
                  markers: [
                    _pinFor(focused, lots, filters, now, frozen: frozen, selected: true),
                  ],
                ),
            ],
          ),
          const _StatusBarScrim(),
          SafeArea(
            child: Column(
              children: [
                _SearchBar(
                  onLocate: () {
                    if (focused != null) {
                      // Leaving the carpark turns following back on.
                      context.go(Routes.find);
                    } else {
                      _followUser();
                    }
                    // Location was off or refused: ask again. Once located,
                    // fixes keep coming without asking.
                    if (userPoint == null) ref.invalidate(userLocationProvider);
                  },
                ),
                const _FilterChips(),
                const LiveFeedStatusBanner(),
              ],
            ),
          ),
          _NearestSheet(
            carparks: visible,
            from: focused?.location ?? userPoint ?? singaporeCentre,
            measureDistance: focused != null || userPoint != null,
            title: focused != null ? 'Near ${shortNameOf(focused)}' : sheetTitle,
            onClearFocus: focused != null ? () => context.go(Routes.find) : null,
          ),
        ],
      ),
    );
  }

  Marker _pinFor(
    Carpark carpark,
    LiveLots lots,
    FindFilters filters,
    DateTime now, {
    required Set<String> frozen,
    bool selected = false,
  }) {
    final live = lots.availabilityOf(carpark.id);
    return Marker(
      key: ValueKey(carpark.id),
      point: carpark.location,
      width: selected ? 60 : 48,
      height: selected ? 52 : 44,
      child: _Pin(
        name: switch (carpark) {
          CarparkInfo(:final number) => 'Carpark $number',
          DataMallCarpark(:final name) => name,
        },
        selected: selected,
        count: filters.countFor(live),
        lotType: filters.lotType,
        stale: live?.isStaleAt(now) ?? false,
        frozen: frozen.contains(carpark.id),
        onTap: () => context.push(Routes.carpark(carpark.id)),
      ),
    );
  }
}

/// A carpark pin: free lots on a colour showing how easy parking is.
class _Pin extends StatelessWidget {
  const _Pin({
    required this.name,
    required this.count,
    required this.lotType,
    required this.stale,
    required this.frozen,
    required this.onTap,
    this.selected = false,
  });

  /// What the pin is read out as: `Carpark BE12`, or a DataMall name.
  final String name;

  /// The carpark the map was opened for: ringed and slightly larger.
  final bool selected;
  final LotCount? count;
  final LotType lotType;
  final bool stale;

  /// Counts unchanged for days: dimmed like a stale pin, and said aloud.
  final bool frozen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final level = AvailabilityLevel.of(count);
    final colour = CarparkPalette.light.forLevel(level);
    final label = switch (level) {
      AvailabilityLevel.full => 'Full',
      AvailabilityLevel.unknown => '–',
      _ => '${count!.available}',
    };
    final lots = lotType == LotType.motorcycle ? 'motorcycle lots' : 'car lots';
    return Semantics(
      button: true,
      label: '$name, ${selected ? 'selected, ' : ''}'
          '${level == AvailabilityLevel.unknown ? 'no live data' : '$label free $lots'}'
          '${frozen ? ', may not be live' : ''}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Center(
          child: Opacity(
            opacity: stale || frozen ? 0.55 : 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colour,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white, width: selected ? 2 : 1.5),
                // White then ink ring: visible on both the Default and Night maps.
                boxShadow: [
                  if (selected) const BoxShadow(color: SignageColours.ink, spreadRadius: 2.5),
                  const BoxShadow(blurRadius: 3, color: Color(0x40000000)),
                ],
              ),
              child: Padding(
                padding: selected
                    ? const EdgeInsets.symmetric(horizontal: 8, vertical: 3)
                    : const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(
                  label,
                  style: TextStyle(
                    fontFamily: condensedFontFamily,
                    fontWeight: FontWeight.w700,
                    fontSize: selected ? 18 : 15,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Keeps status-bar icons readable over the map.
class _StatusBarScrim extends StatelessWidget {
  const _StatusBarScrim();

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return IgnorePointer(
      child: Container(
        height: MediaQuery.viewPaddingOf(context).top + 12,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [surface.withValues(alpha: 0.9), surface.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}

class _ClusterBubble extends StatelessWidget {
  const _ClusterBubble({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$count carparks, zoom in to see them',
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: SignageColours.blue.withValues(alpha: 0.9),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Center(
        child: Text(
          '$count',
          style: const TextStyle(
            fontFamily: condensedFontFamily,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    ),
  );
}

class _UserDot extends StatelessWidget {
  const _UserDot();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Your location',
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF1A73E8),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [BoxShadow(blurRadius: 4, color: Color(0x40000000))],
      ),
    ),
  );
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.onLocate});

  final VoidCallback onLocate;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
    child: Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(28),
      color: Theme.of(context).colorScheme.surface,
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: const BorderRadius.horizontal(left: Radius.circular(28)),
              onTap: () => context.push(Routes.search),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    Icon(Icons.search, color: CarparkPalette.of(context).muted),
                    const SizedBox(width: 12),
                    Text(
                      'Carpark no., street or mall',
                      style: TextStyle(color: CarparkPalette.of(context).muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'My location',
            icon: const Icon(Icons.my_location),
            onPressed: onLocate,
          ),
          const SizedBox(width: 4),
        ],
      ),
    ),
  );
}

class _FilterChips extends ConsumerWidget {
  const _FilterChips();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(findFiltersProvider);
    void change(FindFilters next) =>
        ref.read(findFiltersProvider.notifier).change(next);
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final (type, label) in [
            (LotType.car, 'Car'),
            (LotType.motorcycle, 'Motorcycle'),
          ])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(label),
                selected: filters.lotType == type,
                onSelected: (_) => change(filters.copyWith(lotType: type)),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilterChip(
              label: const Text('Has free lots'),
              selected: filters.availableOnly,
              onSelected: (on) => change(filters.copyWith(availableOnly: on)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilterChip(
              label: const Text('Free parking'),
              selected: filters.freeParking,
              onSelected: (on) => change(filters.copyWith(freeParking: on)),
            ),
          ),
          FilterChip(
            label: const Text('Night parking'),
            selected: filters.nightParking,
            onSelected: (on) => change(filters.copyWith(nightParking: on)),
          ),
        ],
      ),
    );
  }
}

class _NearestSheet extends StatelessWidget {
  const _NearestSheet({
    required this.carparks,
    required this.from,
    required this.measureDistance,
    required this.title,
    required this.onClearFocus,
  });

  final List<Carpark> carparks;

  /// Carparks are sorted by distance from here.
  final LatLng from;

  /// Show distances only when [from] is the user, not the fallback centre.
  final bool measureDistance;
  final String title;

  /// Returns to the user's surroundings; null when no carpark is focused.
  final VoidCallback? onClearFocus;

  @override
  Widget build(BuildContext context) {
    const distance = Distance();
    final nearest = [...carparks]
      ..sort((a, b) => distance(from, a.location).compareTo(distance(from, b.location)));
    final text = Theme.of(context).textTheme;
    return DraggableScrollableSheet(
      initialChildSize: 0.3,
      minChildSize: 0.12,
      maxChildSize: 0.85,
      snap: true,
      builder: (context, scroll) => Material(
        elevation: 8,
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
        clipBehavior: Clip.antiAlias,
        child: ListView(
          controller: scroll,
          padding: EdgeInsets.zero,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 8),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: CarparkPalette.of(context).muted.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(16, onClearFocus == null ? 4 : 0, 4, 0),
              child: Row(
                children: [
                  Expanded(child: Text(title, style: text.titleMedium)),
                  if (onClearFocus != null)
                    IconButton(
                      tooltip: 'Show nearest to me',
                      icon: const Icon(Icons.close),
                      onPressed: onClearFocus,
                    ),
                ],
              ),
            ),
            // Tile attribution lives here because the sheet covers the map's
            // bottom edge; OneMap's terms require the logo and this text.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
              child: Row(
                children: [
                  Image.network(
                    'https://www.onemap.gov.sg/web-assets/images/logo/om_logo.png',
                    width: 14,
                    height: 14,
                    semanticLabel: 'OneMap logo',
                    errorBuilder: (_, _, _) => const SizedBox(width: 14),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'OneMap © contributors | Singapore Land Authority',
                      style: text.labelSmall?.copyWith(
                        color: CarparkPalette.of(context).muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (nearest.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('No carparks match these filters.'),
              ),
            for (final carpark in nearest.take(_nearestCount))
              CarparkRow(
                carpark: carpark,
                from: measureDistance ? from : null,
                onTap: () => context.push(Routes.carpark(carpark.id)),
              ),
          ],
        ),
      ),
    );
  }
}
