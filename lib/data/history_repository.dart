/// Placeholder for the separate history API service (not built yet).
///
/// The brief asks for this seam to exist now, behind
/// `AppConfig.historyEnabled`, so the History screen and "usual for this time"
/// comparisons can be added without reshaping the data layer. There is
/// deliberately no implementation and no provider until the service exists.
library;

// DEBT: interface without an implementation, kept on purpose per HANDOFF.md
// ("Later"). Shape the methods against the real service API when it exists.

/// How full a carpark usually is, per weekday (1 = Monday) and hour (0–23).
class OccupancyProfile {
  const OccupancyProfile({required this.carparkNumber, required this.usualFreeRatio});

  final String carparkNumber;

  /// `usualFreeRatio[weekday]![hour]` is the typical share of car lots free.
  final Map<int, Map<int, double>> usualFreeRatio;
}

abstract interface class HistoryRepository {
  /// The weekday × hour profile for [carparkNumber].
  Future<OccupancyProfile> occupancyProfile(String carparkNumber);
}
