/// Lot types reported by the carpark availability feed, and how full a
/// carpark is for a given lot type.
library;

/// A kind of parking lot, keyed by the feed's `lot_type` code.
enum LotType {
  car('C'),
  motorcycle('Y'),
  heavyVehicle('H');

  const LotType(this.code);

  final String code;

  /// The lot type for a feed code, or null for codes this app ignores
  /// (the feed also carries e.g. `S`, seen with stale zero counts).
  static LotType? fromCode(String code) {
    for (final type in values) {
      if (type.code == code) return type;
    }
    return null;
  }
}

/// Free lots of one type at one carpark, and the total when it is known.
///
/// data.gov.sg gives both for HDB carparks. LTA DataMall gives free lots only,
/// so its counts have a null [total].
///
/// The feed occasionally reports more available than total lots (seen live:
/// 64 of 46), so [freeRatio] clamps to 0..1 rather than trusting the numbers.
class LotCount {
  const LotCount({required this.available, required this.total});

  /// A count with no known total (DataMall).
  const LotCount.freeOnly(this.available) : total = null;

  final int available;

  /// Null when the source gives free lots only.
  final int? total;

  /// The share of lots free; null without a [total].
  double? get freeRatio => switch (total) {
    null => null,
    final total when total <= 0 => 0,
    final total => available.clamp(0, total).toDouble() / total,
  };

  @override
  bool operator ==(Object other) =>
      other is LotCount && other.available == available && other.total == total;

  @override
  int get hashCode => Object.hash(available, total);

  @override
  String toString() => 'LotCount($available/${total ?? '?'})';
}

/// How easy it is to find a lot: drives pin and numeral colour.
enum AvailabilityLevel {
  /// At least [lowRatio] of lots free, or with no total, at least
  /// [plentyWithoutTotal] lots free.
  plenty,

  /// Some lots free, but fewer than that.
  low,

  /// No lots free.
  full,

  /// No reading, or a carpark reporting zero total lots.
  unknown;

  /// Below this share of free lots a carpark counts as [low]. From the brief.
  static const lowRatio = 0.15;

  /// Without a total, a carpark with fewer free lots than this counts as
  /// [low]. Decided with the DataMall integration (HANDOFF.md, 2026-12-04).
  static const plentyWithoutTotal = 30;

  static AvailabilityLevel of(LotCount? count) {
    if (count == null) return unknown;
    final total = count.total;
    if (total != null && total <= 0) return unknown;
    if (count.available <= 0) return full;
    final plenty = total == null
        ? count.available >= plentyWithoutTotal
        : count.freeRatio! >= lowRatio;
    return plenty ? AvailabilityLevel.plenty : low;
  }
}
