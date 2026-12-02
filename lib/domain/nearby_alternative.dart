/// Suggests a nearby carpark with room when the one you are looking at is
/// filling up.
library;

import 'package:latlong2/latlong.dart';

import 'carpark_info.dart';
import 'live_snapshot.dart';
import 'lots.dart';

class NearbyAlternative {
  const NearbyAlternative({
    required this.carpark,
    required this.availability,
    required this.distanceMetres,
  });

  final CarparkInfo carpark;
  final LiveAvailability availability;
  final double distanceMetres;
}

/// The nearest carpark to [target], within [radiusMetres], whose car lots are
/// at [AvailabilityLevel.plenty] in [snapshot]. Null when there is none.
NearbyAlternative? nearbyAlternative({
  required CarparkInfo target,
  required Iterable<CarparkInfo> candidates,
  required LiveSnapshot snapshot,
  double radiusMetres = 800,
}) {
  const distance = Distance();
  NearbyAlternative? best;
  for (final candidate in candidates) {
    if (candidate.number == target.number) continue;
    final availability = snapshot.availabilityOf(candidate.number);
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
