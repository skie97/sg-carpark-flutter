/// Building blocks every screen uses to show a carpark and its live lots.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatting.dart';
import '../../core/palette.dart';
import '../../core/theme.dart';
import '../../data/live_availability_source.dart';
import '../../data/live_feed.dart';
import '../../domain/carpark.dart';
import '../../domain/lots.dart';
import '../../domain/trend.dart';

/// The badge text for [carpark]: the HDB carpark number, or for DataMall
/// carparks, whose ids mean nothing to people, what kind of carpark it is.
String badgeLabelOf(Carpark carpark) => switch (carpark) {
  CarparkInfo(:final number) => number,
  DataMallCarpark(agency: DataMallAgency.lta) => 'Mall',
  DataMallCarpark(agency: DataMallAgency.ura) => 'URA',
};

/// How a carpark is named in short: the HDB carpark number, or the DataMall
/// carpark's name.
String shortNameOf(Carpark carpark) => switch (carpark) {
  CarparkInfo(:final number) => number,
  DataMallCarpark(:final name) => name,
};

/// A carpark number (or [badgeLabelOf]) in a blue rounded square, like HDB
/// signage.
class CarparkCodeBadge extends StatelessWidget {
  const CarparkCodeBadge(this.number, {super.key, this.large = false});

  final String number;
  final bool large;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minWidth: large ? 64 : 48),
    padding: EdgeInsets.symmetric(horizontal: 8, vertical: large ? 8 : 6),
    decoration: BoxDecoration(
      color: SignageColours.blue,
      borderRadius: BorderRadius.circular(large ? 10 : 8),
    ),
    child: Text(
      number,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontFamily: condensedFontFamily,
        fontWeight: FontWeight.w700,
        fontSize: large ? 24 : 17,
        color: Colors.white,
        height: 1.1,
      ),
    ),
  );
}

/// Free lots as a big condensed numeral coloured by availability; "Full" at
/// zero and "–" with no reading.
class FreeLotsNumeral extends StatelessWidget {
  const FreeLotsNumeral(this.count, {super.key, this.fontSize = 28, this.stale = false});

  final LotCount? count;
  final double fontSize;

  /// Stale readings are drawn muted, so they don't read as current.
  final bool stale;

  @override
  Widget build(BuildContext context) {
    final palette = CarparkPalette.of(context);
    final level = AvailabilityLevel.of(count);
    final label = switch (level) {
      AvailabilityLevel.unknown => '–',
      AvailabilityLevel.full => 'Full',
      _ => '${count!.available}',
    };
    return Text(
      label,
      style: TextStyle(
        fontFamily: condensedFontFamily,
        fontWeight: FontWeight.w700,
        fontSize: level == AvailabilityLevel.full ? fontSize * 0.7 : fontSize,
        height: 1,
        color: stale ? palette.muted : palette.forLevel(level),
      ),
    );
  }
}

extension TrendTagLabel on TrendTag {
  String get label => switch (this) {
    TrendTag.fillingFast => 'Filling fast',
    TrendTag.steady => 'Steady',
    TrendTag.emptying => 'Emptying',
  };
}

/// A one-line trend, e.g. "−20 in 30 min · Filling fast".
class TrendLine extends StatelessWidget {
  const TrendLine(this.trend, {super.key});

  final Trend trend;

  @override
  Widget build(BuildContext context) {
    final palette = CarparkPalette.of(context);
    return Text(
      '${formatLotChange(trend.change)} in 30 min · ${trend.tag.label}',
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: trend.tag == TrendTag.fillingFast ? palette.low : palette.muted,
        fontWeight: trend.tag == TrendTag.fillingFast ? FontWeight.w600 : null,
      ),
    );
  }
}

/// A slim banner when the latest refresh failed: says what is shown instead.
/// Shows nothing while the feed is healthy.
// DEBT: reports data.gov.sg failures only. When the DataMall proxy fails,
// mall and URA carparks keep the last answer and dim once it is 30 min old,
// with no message saying why.
class LiveFeedStatusBanner extends ConsumerWidget {
  const LiveFeedStatusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(liveFeedProvider);
    final failure = feed.failure;
    if (failure == null) return const SizedBox.shrink();
    final reason = switch (failure.kind) {
      LiveFetchFailureKind.rateLimited => 'Live data is busy',
      LiveFetchFailureKind.network => 'Can’t reach live data',
      LiveFetchFailureKind.badResponse => 'Live data unavailable',
    };
    final shown = feed.current == null
        ? 'retrying soon'
        : 'showing ${formatSingaporeClock(feed.current!.takenAt)}';
    final palette = CarparkPalette.of(context);
    return Material(
      color: palette.lowTint,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Icon(Icons.cloud_off, size: 18, color: palette.low),
            const SizedBox(width: 8),
            Expanded(child: Text('$reason — $shown')),
          ],
        ),
      ),
    );
  }
}
