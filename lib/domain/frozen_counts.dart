/// Spotting carparks whose counts have stopped changing.
///
/// Some carparks report the same numbers for days while the feed keeps
/// moving their `update_datetime` (seen: TB23 at 27 of 50 car lots, BM28 at
/// 0 for every lot type, both for over a week), so the 30-minute stale rule
/// never catches them. Comparing snapshots far apart in time does.
library;

import 'live_snapshot.dart';
import 'lots.dart';

/// Carparks whose every lot type (free and total) is identical in all
/// [snapshots]. A carpark is only judged when every snapshot is present and
/// has it, so a missing one gives no verdict rather than a false alarm.
///
/// Full carparks are judged like any other: one stuck at 0 for every lot
/// type for days is as broken as one stuck at 27.
Set<String> frozenCarparks(List<LiveSnapshot?> snapshots) {
  if (snapshots.length < 2 || snapshots.contains(null)) return const {};
  final [first!, ...rest] = snapshots;
  return {
    for (final MapEntry(key: number, value: live) in first.availability.entries)
      if (rest.every(
        (snapshot) => switch (snapshot!.availabilityOf(number)) {
          final other? => _sameLots(other.lots, live.lots),
          null => false,
        },
      ))
        number,
  };
}

bool _sameLots(Map<LotType, LotCount> a, Map<LotType, LotCount> b) =>
    a.length == b.length && a.entries.every((entry) => b[entry.key] == entry.value);
