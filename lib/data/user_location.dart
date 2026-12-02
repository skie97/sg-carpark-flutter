/// The user's current location, for centring the map and measuring distance.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Where the map opens when the user's location is unavailable.
const singaporeCentre = LatLng(1.3521, 103.8198);

/// The user's location, or null when it is unavailable: location services are
/// off, permission is denied, or no fix arrives in time. Callers fall back to
/// [singaporeCentre] and hide distances. Not retried automatically: the user
/// changes those conditions, and invalidating the provider asks again.
final userLocationProvider = FutureProvider<LatLng?>((_) async {
  if (!await Geolocator.isLocationServiceEnabled()) return null;
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.denied ||
      permission == LocationPermission.deniedForever) {
    return null;
  }
  try {
    final position =
        await Geolocator.getLastKnownPosition() ??
        await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 8),
          ),
        );
    return LatLng(position.latitude, position.longitude);
  } on TimeoutException {
    return null;
  } on LocationServiceDisabledException {
    return null;
  }
}, retry: (_, _) => null);
