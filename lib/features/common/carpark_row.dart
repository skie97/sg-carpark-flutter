import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/clock.dart';
import '../../core/formatting.dart';
import '../../core/palette.dart';
import '../../data/carpark_lookup.dart';
import '../../data/reference_snapshots.dart';
import '../../domain/carpark.dart';
import 'live_widgets.dart';

/// One carpark in a list: badge, name (HDB address), distance, live free lots.
/// Shared by Search and the Find sheet.
class CarparkRow extends ConsumerWidget {
  const CarparkRow({
    super.key,
    required this.carpark,
    required this.from,
    required this.onTap,
  });

  final Carpark carpark;

  /// Distance is measured from here; hidden when null.
  final LatLng? from;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(
      liveLotsProvider.select((lots) => lots.availabilityOf(carpark.id)),
    );
    final stale = live?.isStaleAt(ref.watch(clockProvider)()) ?? false;
    final text = Theme.of(context).textTheme;
    final muted = CarparkPalette.of(context).muted;
    final from = this.from;
    final details = [
      if (from != null) formatDistance(const Distance()(from, carpark.location)),
      if (stale) 'not updated recently',
      if (ref.watch(frozenCarparksProvider).contains(carpark.id))
        'may not be live',
    ].join(' · ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            CarparkCodeBadge(badgeLabelOf(carpark)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(carpark.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                  if (details.isNotEmpty)
                    Text(details, style: text.bodySmall?.copyWith(color: muted)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FreeLotsNumeral(live?.car, stale: stale),
                if (live?.car case final car? when car.available > 0)
                  Text('free', style: text.bodySmall?.copyWith(color: muted)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
