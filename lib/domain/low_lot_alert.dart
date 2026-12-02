/// Decides which saved carparks need a low-lots alert.
library;

import 'saved_carpark.dart';

class LowLotAlert {
  const LowLotAlert({required this.carpark, required this.freeLots});

  final SavedCarpark carpark;
  final int freeLots;

  @override
  bool operator ==(Object other) =>
      other is LowLotAlert &&
      other.carpark == carpark &&
      other.freeLots == freeLots;

  @override
  int get hashCode => Object.hash(carpark, freeLots);
}

/// Alerts for saved carparks with alerts on whose free car lots are now below
/// their threshold.
///
/// Alerts fire on the *crossing*: a carpark that was already below its
/// threshold at the previous check is not alerted again, so a periodic check
/// doesn't repeat the same notification. With no previous reading, being below
/// counts as a crossing.
List<LowLotAlert> lowLotAlerts({
  required List<SavedCarpark> saved,
  required Map<String, int> previousFreeLots,
  required Map<String, int> currentFreeLots,
}) => [
  for (final carpark in saved)
    if (carpark.alertEnabled)
      if (currentFreeLots[carpark.number] case final current?)
        if (current < carpark.alertThreshold &&
            (previousFreeLots[carpark.number] ?? carpark.alertThreshold) >=
                carpark.alertThreshold)
          LowLotAlert(carpark: carpark, freeLots: current),
];
