/// Free lots at one carpark over the past 3 hours, in 15-minute steps: the
/// detail screen's bars.
library;

import 'live_snapshot.dart';
import 'lots.dart';

const historyStep = Duration(minutes: 15);
const historyWindow = Duration(hours: 3);
final _historySlotCount = historyWindow.inMinutes ~/ historyStep.inMinutes;

/// The past times the bars show, oldest first: the twelve 15-minute
/// boundaries ending at or just before [now] (e.g. 11:15 … 14:00 for 14:11).
/// The current reading follows them as the last bar.
///
/// Boundaries rather than `now − 15 min` steps, so the same times recur from
/// one minute to the next and each past snapshot is fetched only once.
List<DateTime> historySlots(DateTime now) {
  final utc = now.toUtc();
  final step = historyStep.inMilliseconds;
  final latest = DateTime.fromMillisecondsSinceEpoch(
    utc.millisecondsSinceEpoch ~/ step * step,
    isUtc: true,
  );
  return [
    for (var i = _historySlotCount - 1; i >= 0; i--)
      latest.subtract(historyStep * i),
  ];
}

/// One bar: free car lots at [at], or null when there is no reading.
class LotHistoryBar {
  const LotHistoryBar({required this.at, required this.car, this.isCurrent = false});

  final DateTime at;
  final LotCount? car;

  /// The live reading rather than a past one.
  final bool isCurrent;
}

/// Bars for [carparkNumber]: one per slot (empty when that snapshot hasn't
/// been fetched or lacks the carpark), then the [current] reading.
List<LotHistoryBar> carLotHistory(
  String carparkNumber, {
  required List<DateTime> slots,
  required Map<DateTime, LiveSnapshot> snapshotsBySlot,
  required LiveSnapshot? current,
}) => [
  for (final slot in slots)
    LotHistoryBar(
      at: slot,
      car: snapshotsBySlot[slot]?.availabilityOf(carparkNumber)?.car,
    ),
  if (current != null)
    LotHistoryBar(
      at: current.takenAt,
      car: current.availabilityOf(carparkNumber)?.car,
      isCurrent: true,
    ),
];
