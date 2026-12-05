import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hdb_carpark/data/user_location.dart';
import 'package:latlong2/latlong.dart';

Position _at(double latitude, double longitude) => Position(
  latitude: latitude,
  longitude: longitude,
  timestamp: DateTime.utc(2026, 12, 3),
  accuracy: 10,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

class _FakeGeolocator extends GeolocatorPlatform {
  bool servicesOn = true;
  LocationPermission permission = LocationPermission.whileInUse;
  Position? lastKnown;
  LocationSettings? askedWith;
  var positionsCancelled = false;
  late final positions = StreamController<Position>(
    onCancel: () => positionsCancelled = true,
  );

  @override
  Future<bool> isLocationServiceEnabled() async => servicesOn;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async => permission;

  @override
  Future<Position?> getLastKnownPosition({bool forceLocationManager = false}) async =>
      lastKnown;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    askedWith = locationSettings;
    return positions.stream;
  }
}

void main() {
  late _FakeGeolocator geolocator;

  setUp(() => geolocator = _FakeGeolocator());

  group('fix settings', () {
    test('should_ask_android_for_a_fix_every_second_after_two_metres', () {
      final settings = fixSettingsFor(TargetPlatform.android) as AndroidSettings;

      expect(settings.accuracy, LocationAccuracy.high);
      expect(settings.distanceFilter, 2);
      expect(settings.intervalDuration, const Duration(seconds: 1));
    });

    test('should_ask_ios_for_a_fix_after_two_metres', () {
      final settings = fixSettingsFor(TargetPlatform.iOS);

      expect(settings, isA<AppleSettings>());
      expect(settings.accuracy, LocationAccuracy.high);
      expect(settings.distanceFilter, 2);
    });

    test('should_watch_with_the_given_settings', () async {
      final settings = fixSettingsFor(TargetPlatform.android);
      final subscription = watchUserLocation(geolocator, settings: settings).listen((_) {});
      await pumpEventQueue();

      expect(geolocator.askedWith, same(settings));
      await subscription.cancel();
    });
  });

  test('should_give_last_known_point_then_every_new_fix', () async {
    geolocator.lastKnown = _at(1.30, 103.80);
    final readings = <UserLocation>[];
    final subscription = watchUserLocation(geolocator).listen(readings.add);
    await pumpEventQueue();

    geolocator.positions
      ..add(_at(1.31, 103.81))
      ..add(_at(1.32, 103.82));
    await pumpEventQueue();

    expect(readings.map((r) => r.pointIfKnown), [
      const LatLng(1.30, 103.80),
      const LatLng(1.31, 103.81),
      const LatLng(1.32, 103.82),
    ]);
    await subscription.cancel();
  });

  test('should_stop_the_gps_when_cancelled_while_standing_still', () async {
    final subscription = watchUserLocation(geolocator).listen((_) {});
    await pumpEventQueue();
    geolocator.positions.add(_at(1.31, 103.81));
    await pumpEventQueue();

    await subscription.cancel();

    expect(geolocator.positionsCancelled, isTrue);
  });

  test('should_say_no_fix_when_none_arrives_in_time_then_locate_when_one_does', () {
    fakeAsync((async) {
      final readings = <UserLocation>[];
      watchUserLocation(
        geolocator,
        firstFixTimeout: const Duration(seconds: 20),
      ).listen(readings.add);

      async.elapse(const Duration(seconds: 21));
      expect(readings.map((r) => r is LocationUnavailable ? r.problem : null), [
        LocationProblem.noFix,
      ]);

      geolocator.positions.add(_at(1.31, 103.81));
      async.flushMicrotasks();
      expect(readings.last.pointIfKnown, const LatLng(1.31, 103.81));
    });
  });

  test('should_not_say_no_fix_while_standing_still_after_a_fix', () {
    fakeAsync((async) {
      final readings = <UserLocation>[];
      watchUserLocation(
        geolocator,
        firstFixTimeout: const Duration(seconds: 20),
      ).listen(readings.add);

      geolocator.positions.add(_at(1.31, 103.81));
      async.elapse(const Duration(minutes: 5));

      expect(readings, hasLength(1));
      expect(readings.single, isA<Located>());
    });
  });

  test('should_say_not_allowed_when_permission_denied', () async {
    geolocator.permission = LocationPermission.deniedForever;

    final readings = await watchUserLocation(geolocator).toList();

    expect(readings.single, isA<LocationUnavailable>().having(
      (r) => r.problem,
      'problem',
      LocationProblem.notAllowed,
    ));
  });

  test('should_say_services_off_when_switched_off_mid_stream', () async {
    final readings = <UserLocation>[];
    final done = Completer<void>();
    watchUserLocation(geolocator).listen(readings.add, onDone: done.complete);
    await pumpEventQueue();

    geolocator.positions
      ..add(_at(1.31, 103.81))
      ..addError(const LocationServiceDisabledException());
    await done.future;

    expect(readings.last, isA<LocationUnavailable>().having(
      (r) => r.problem,
      'problem',
      LocationProblem.servicesOff,
    ));
  });
}
