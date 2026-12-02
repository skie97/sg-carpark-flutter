/// One snapshot of live lot availability for every HDB carpark, parsed from
/// `GET /v1/transport/carpark-availability`.
library;

import 'lots.dart';

/// Live lots at one carpark.
class LiveAvailability {
  const LiveAvailability({
    required this.carparkNumber,
    required this.lots,
    required this.updatedAt,
  });

  /// A reading older than this is shown as stale.
  static const staleAfter = Duration(minutes: 30);

  final String carparkNumber;

  /// At least one entry; a carpark with no usable lot type is not represented.
  final Map<LotType, LotCount> lots;

  /// When the carpark last reported (UTC): the car reading's time when there
  /// is one, since car lots are what the app shows by default.
  final DateTime updatedAt;

  LotCount? get car => lots[LotType.car];

  bool isStaleAt(DateTime now) => now.difference(updatedAt) > staleAfter;
}

/// Live availability for all carparks at one moment.
class LiveSnapshot {
  const LiveSnapshot({required this.takenAt, required this.availability});

  /// When the feed produced this snapshot (UTC).
  final DateTime takenAt;

  /// Keyed by carpark number.
  final Map<String, LiveAvailability> availability;

  LiveAvailability? availabilityOf(String carparkNumber) =>
      availability[carparkNumber];

  /// Parses the feed's JSON body.
  ///
  /// Lot numbers arrive as strings and are parsed defensively: unparseable
  /// numbers and unknown lot types are dropped. One carpark number can appear
  /// in several entries, each holding different lot types (seen live: C14M
  /// has car lots in one entry, motorcycle and heavy lots in another), so
  /// entries are merged per carpark *and lot type*, keeping the latest reading
  /// of each type.
  ///
  /// Throws [FormatException] when the body lacks `items[0]` or its timestamp.
  static LiveSnapshot parse(Map<String, dynamic> json) {
    final items = json['items'];
    if (items is! List || items.isEmpty || items.first is! Map) {
      throw const FormatException('carpark availability: no items');
    }
    final item = items.first as Map;
    final takenAt = _parseTime(item['timestamp']);
    if (takenAt == null) {
      throw const FormatException('carpark availability: bad timestamp');
    }

    final readings = <String, Map<LotType, (LotCount, DateTime)>>{};
    final entries = item['carpark_data'];
    for (final entry in entries is List ? entries : const []) {
      if (entry is! Map) continue;
      final number = entry['carpark_number'];
      final updatedAt = _parseTime(entry['update_datetime']);
      final info = entry['carpark_info'];
      if (number is! String || updatedAt == null || info is! List) continue;

      final byType = readings.putIfAbsent(number, () => {});
      for (final lot in info) {
        if (lot is! Map) continue;
        final type = LotType.fromCode('${lot['lot_type']}');
        final available = int.tryParse('${lot['lots_available']}');
        final total = int.tryParse('${lot['total_lots']}');
        if (type == null || available == null || total == null) continue;
        final existing = byType[type];
        if (existing == null || updatedAt.isAfter(existing.$2)) {
          byType[type] = (
            LotCount(available: available, total: total),
            updatedAt,
          );
        }
      }
    }

    return LiveSnapshot(
      takenAt: takenAt,
      availability: {
        for (final MapEntry(key: number, value: byType) in readings.entries)
          if (byType.isNotEmpty)
            number: LiveAvailability(
              carparkNumber: number,
              lots: {for (final e in byType.entries) e.key: e.value.$1},
              updatedAt:
                  byType[LotType.car]?.$2 ??
                  byType.values
                      .map((r) => r.$2)
                      .reduce((a, b) => a.isAfter(b) ? a : b),
            ),
      },
    );
  }

  /// Feed times either carry an offset (`timestamp`) or are bare local
  /// Singapore time (`update_datetime`); bare ones get +08:00.
  static DateTime? _parseTime(Object? raw) {
    if (raw is! String) return null;
    final hasOffset = RegExp(r'(Z|[+-]\d\d:\d\d)$').hasMatch(raw);
    return DateTime.tryParse(hasOffset ? raw : '$raw+08:00')?.toUtc();
  }
}
