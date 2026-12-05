/// Suggests a nearby carpark with room when the one you are looking at is
/// filling up.
library;

import 'package:latlong2/latlong.dart';

import 'carpark.dart';
import 'live_snapshot.dart';
import 'lots.dart';

class NearbyAlternative {
  const NearbyAlternative({
    required this.carpark,
    required this.availability,
    required this.distanceMetres,
  });

  final Carpark carpark;
  final LiveAvailability availability;
  final double distanceMetres;
}

/// The nearest carpark to [target], within [radiusMetres], whose car lots are
/// at [AvailabilityLevel.plenty] by [availabilityOf]. HDB and DataMall
/// carparks both qualify. Null when there is none.
NearbyAlternative? nearbyAlternative({
  required Carpark target,
  required Iterable<Carpark> candidates,
  required LiveAvailability? Function(String id) availabilityOf,
  double radiusMetres = 800,
}) {
  const distance = Distance();
  NearbyAlternative? best;
  for (final candidate in candidates) {
    if (candidate.id == target.id) continue;
    final availability = availabilityOf(candidate.id);
    if (AvailabilityLevel.of(availability?.car) != AvailabilityLevel.plenty) {
      continue;
    }
    final metres = distance(target.location, candidate.location);
    if (metres > radiusMetres) continue;
    if (best == null || metres < best.distanceMetres) {
      best = NearbyAlternative(
        carpark: candidate,
        availability: availability!,
        distanceMetres: metres,
      );
    }
  }
  return best;
}
