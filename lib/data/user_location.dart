/// The user's current location, for centring the map and measuring distance.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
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

/// How the app asks for fixes on [platform]: fine enough to tell
/// neighbouring carparks apart, and often enough (every 2 m moved; on
/// Android at most once a second) that the dot can glide between them
/// rather than jump. Standing still stays quiet, and fixes stop whenever the
/// app is hidden, so the cost is a little GPS work while the map is open.
LocationSettings fixSettingsFor(TargetPlatform platform) => switch (platform) {
  TargetPlatform.android => AndroidSettings(
    accuracy: LocationAccuracy.high,
    distanceFilter: _fixDistanceMetres,
    intervalDuration: const Duration(seconds: 1),
  ),
  TargetPlatform.iOS || TargetPlatform.macOS => AppleSettings(
    accuracy: LocationAccuracy.high,
    distanceFilter: _fixDistanceMetres,
  ),
  _ => const LocationSettings(
    accuracy: LocationAccuracy.high,
    distanceFilter: _fixDistanceMetres,
  ),
};

const _fixDistanceMetres = 2;

/// The user's location as it changes: the last known point at once (it may
/// be old, but puts the map near the user), then every new fix.
///
/// Never errors: every reason a fix can't be had is a [LocationUnavailable].
/// [LocationProblem.noFix] is reported only when no fix at all has arrived
/// within [firstFixTimeout]; once located, silence just means not moving.
/// Ends after reporting that location is off or not allowed.
///
/// Built on a controller rather than `async*`: a generator waiting in
/// `await for` only sees a cancel at its next `yield`, so the GPS would stay
/// on until the user next moved.
///
/// [settings] defaults to [fixSettingsFor] the current platform.
Stream<UserLocation> watchUserLocation(
  GeolocatorPlatform geolocator, {
  Duration firstFixTimeout = const Duration(seconds: 20),
  LocationSettings? settings,
}) {
  late final StreamController<UserLocation> readings;
  StreamSubscription<Position?>? fixes;
  var cancelled = false;

  void end(LocationProblem problem) {
    readings.add(LocationUnavailable(problem));
    unawaited(fixes?.cancel());
    unawaited(readings.close());
  }

  Future<void> begin() async {
    final refusal = await _refusal(geolocator);
    if (cancelled) return;
    if (refusal != null) return end(refusal);

    final lastKnown = await geolocator.getLastKnownPosition();
    if (cancelled) return;
    var located = lastKnown != null;
    if (lastKnown != null) readings.add(_located(lastKnown));

    fixes = geolocator
        .getPositionStream(
          locationSettings: settings ?? fixSettingsFor(defaultTargetPlatform),
        )
        // null marks "no fix yet" from the timeout below.
        .map<Position?>((fix) => fix)
        .timeout(
          firstFixTimeout,
          onTimeout: (sink) {
            if (!located) sink.add(null);
          },
        )
        .listen(
          (fix) {
            if (fix == null) {
              readings.add(const LocationUnavailable(LocationProblem.noFix));
            } else {
              located = true;
              readings.add(_located(fix));
            }
          },
          onError: (Object error) => switch (error) {
            LocationServiceDisabledException() => end(LocationProblem.servicesOff),
            PermissionDeniedException() => end(LocationProblem.notAllowed),
            // Anything else is a missed fix; the next one may still come.
            _ => null,
          },
        );
  }

  readings = StreamController<UserLocation>(
    onListen: () => unawaited(begin()),
    onCancel: () {
      cancelled = true;
      return fixes?.cancel();
    },
  );
  return readings.stream;
}

/// Why location can't be used at all, asking for permission if not yet
/// decided; null when it can.
Future<LocationProblem?> _refusal(GeolocatorPlatform geolocator) async {
  if (!await geolocator.isLocationServiceEnabled()) {
    return LocationProblem.servicesOff;
  }
  var permission = await geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await geolocator.requestPermission();
  }
  return switch (permission) {
    LocationPermission.denied || LocationPermission.deniedForever => LocationProblem.notAllowed,
    _ => null,
  };
}

Located _located(Position position) =>
    Located(LatLng(position.latitude, position.longitude));

/// The user's location, kept current while the app is visible. Fixes stop
/// while the app is hidden (no GPS in the background) and restart, with a
/// fresh permission check, when it returns. Invalidating the provider (the
/// map's "My location" button) also asks again.
final userLocationProvider = StreamProvider<UserLocation>((ref) {
  final readings = StreamController<UserLocation>();
  StreamSubscription<UserLocation>? watching;
  void start() => watching ??= watchUserLocation(
    GeolocatorPlatform.instance,
  ).listen(readings.add);
  void stop() {
    unawaited(watching?.cancel());
    watching = null;
  }

  final lifecycle = AppLifecycleListener(onResume: start, onHide: stop);
  start();
  ref.onDispose(() {
    stop();
    lifecycle.dispose();
    unawaited(readings.close());
  });
  return readings.stream;
}, retry: (_, _) => null);
