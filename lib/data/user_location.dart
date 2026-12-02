/// The user's current location, for centring the map and measuring distance.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Where the map opens when the user's location is unavailable.
const singaporeCentre = LatLng(1.3521, 103.8198);

/// Either where the user is, or why that isn't known.
sealed class UserLocation {
  const UserLocation();

  /// The point when [Located]; null otherwise.
  LatLng? get pointIfKnown => switch (this) {
    Located(:final point) => point,
    LocationUnavailable() => null,
  };
}

final class Located extends UserLocation {
  const Located(this.point);

  final LatLng point;
}

enum LocationProblem {
  /// Location services are switched off on the device.
  servicesOff,

  /// The user denied permission, now or permanently.
  notAllowed,

  /// Allowed, but no fix arrived in time (common right after boot).
  noFix,
}

final class LocationUnavailable extends UserLocation {
  const LocationUnavailable(this.problem);

  final LocationProblem problem;
}

/// The user's location. Never fails: every reason it can't be had is a
/// [LocationUnavailable]. Not retried automatically; invalidating the provider
/// (the map's "My location" button) asks again.
final userLocationProvider = FutureProvider<UserLocation>((_) async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    return const LocationUnavailable(LocationProblem.servicesOff);
  }
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.denied ||
      permission == LocationPermission.deniedForever) {
    return const LocationUnavailable(LocationProblem.notAllowed);
  }
  try {
    final position =
        await Geolocator.getLastKnownPosition() ??
        await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            // The map no longer waits for this, so allow a slow first fix.
            timeLimit: Duration(seconds: 20),
          ),
        );
    return Located(LatLng(position.latitude, position.longitude));
  } on TimeoutException {
    return const LocationUnavailable(LocationProblem.noFix);
  } on LocationServiceDisabledException {
    return const LocationUnavailable(LocationProblem.servicesOff);
  }
}, retry: (_, _) => null);
