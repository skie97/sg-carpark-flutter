/// The short-term trend in free lots at a carpark.
library;

import 'lots.dart';

enum TrendTag { fillingFast, steady, emptying }

/// Change in free lots between an earlier reading and now.
class Trend {
  const Trend({required this.change, required this.tag});

  /// A change of at least this share of total lots is significant.
  /// Starting value from the brief; expected to be tuned.
  static const significantShare = 0.10;

  /// Free lots now minus free lots then; negative means filling.
  final int change;
  final TrendTag tag;

  /// The trend from [before] to [now], or null when there is no earlier
  /// reading to compare against, or no total to judge the change by (LTA
  /// DataMall gives free lots only).
  static Trend? between({required LotCount? before, required LotCount now}) {
    final total = now.total;
    if (before == null || total == null) return null;
    final change = now.available - before.available;
    final threshold = total * significantShare;
    final TrendTag tag;
    if (total > 0 && change <= -threshold) {
      tag = TrendTag.fillingFast;
    } else if (total > 0 && change >= threshold) {
      tag = TrendTag.emptying;
    } else {
      tag = TrendTag.steady;
    }
    return Trend(change: change, tag: tag);
  }
}
