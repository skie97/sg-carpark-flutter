/// Converts Singapore SVY21 grid coordinates to WGS84 latitude/longitude.
///
/// SVY21 is a transverse Mercator projection on the WGS84 ellipsoid with
/// origin 1°22′N 103°50′E, false northing 38744.572 m, false easting
/// 28001.642 m and scale factor 1.0. This is the standard inverse transverse
/// Mercator series (footpoint latitude via the meridian distance), accurate to
/// well under a metre across Singapore.
///
/// Pure Dart (no Flutter imports) so `tool/build_carparks_json.dart` can use it.
library;

import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

const _semiMajorAxis = 6378137.0;
const _flattening = 1 / 298.257223563;
const _originLatitude = 1 + 22 / 60; // 1°22′N
const _originLongitude = 103 + 50 / 60; // 103°50′E
const _falseNorthing = 38744.572;
const _falseEasting = 28001.642;
const _scaleFactor = 1.0;

final _b = _semiMajorAxis * (1 - _flattening);
final _e2 = (2 * _flattening) - (_flattening * _flattening);
final _e4 = _e2 * _e2;
final _e6 = _e4 * _e2;
final _a0 = 1 - (_e2 / 4) - (_e4 * 3 / 64) - (_e6 * 5 / 256);
final _a2 = (3.0 / 8.0) * (_e2 + (_e4 / 4) + (_e6 * 15 / 128));
final _a4 = (15.0 / 256.0) * (_e4 + (_e6 * 3 / 4));
final _a6 = 35 * _e6 / 3072;

double _radians(double degrees) => degrees * math.pi / 180;
double _degrees(double radians) => radians * 180 / math.pi;

double _meridianDistance(double latitudeRadians) =>
    _semiMajorAxis *
    ((_a0 * latitudeRadians) -
        (_a2 * math.sin(2 * latitudeRadians)) +
        (_a4 * math.sin(4 * latitudeRadians)) -
        (_a6 * math.sin(6 * latitudeRadians)));

/// Converts an SVY21 [easting]/[northing] pair (metres) to WGS84.
LatLng svy21ToWgs84({required double easting, required double northing}) {
  final n = (_semiMajorAxis - _b) / (_semiMajorAxis + _b);
  final n2 = n * n;
  final n3 = n2 * n;
  final n4 = n3 * n;
  final g =
      _semiMajorAxis *
      (1 - n) *
      (1 - n2) *
      (1 + (9 * n2 / 4) + (225 * n4 / 64)) *
      (math.pi / 180);

  final northingPrime = northing - _falseNorthing;
  final meridian =
      _meridianDistance(_radians(_originLatitude)) +
      (northingPrime / _scaleFactor);
  final sigma = (meridian / g) * math.pi / 180;

  final footpointLatitude =
      sigma +
      ((3 * n / 2) - (27 * n3 / 32)) * math.sin(2 * sigma) +
      ((21 * n2 / 16) - (55 * n4 / 32)) * math.sin(4 * sigma) +
      (151 * n3 / 96) * math.sin(6 * sigma) +
      (1097 * n4 / 512) * math.sin(8 * sigma);

  final sinLat = math.sin(footpointLatitude);
  final sin2Lat = sinLat * sinLat;
  final rho = _semiMajorAxis * (1 - _e2) / math.pow(1 - _e2 * sin2Lat, 1.5);
  final v = _semiMajorAxis / math.sqrt(1 - _e2 * sin2Lat);
  final psi = v / rho;
  final psi2 = psi * psi;
  final psi3 = psi2 * psi;
  final psi4 = psi3 * psi;
  final t = math.tan(footpointLatitude);
  final t2 = t * t;
  final t4 = t2 * t2;
  final t6 = t4 * t2;

  final eastingPrime = easting - _falseEasting;
  final x = eastingPrime / (_scaleFactor * v);
  final x2 = x * x;
  final x3 = x2 * x;
  final x5 = x3 * x2;
  final x7 = x5 * x2;

  final latFactor = t / (_scaleFactor * rho);
  final latTerm1 = latFactor * ((eastingPrime * x) / 2);
  final latTerm2 =
      latFactor *
      ((eastingPrime * x3) / 24) *
      ((-4 * psi2) + (9 * psi) * (1 - t2) + (12 * t2));
  final latTerm3 =
      latFactor *
      ((eastingPrime * x5) / 720) *
      ((8 * psi4) * (11 - 24 * t2) -
          (12 * psi3) * (21 - 71 * t2) +
          (15 * psi2) * (15 - 98 * t2 + 15 * t4) +
          (180 * psi) * (5 * t2 - 3 * t4) +
          360 * t4);
  final latTerm4 =
      latFactor *
      ((eastingPrime * x7) / 40320) *
      (1385 - 3633 * t2 + 4095 * t4 + 1575 * t6);
  final latitude =
      footpointLatitude - latTerm1 + latTerm2 - latTerm3 + latTerm4;

  final secLat = 1 / math.cos(footpointLatitude);
  final lonTerm1 = x * secLat;
  final lonTerm2 = ((x3 * secLat) / 6) * (psi + 2 * t2);
  final lonTerm3 =
      ((x5 * secLat) / 120) *
      ((-4 * psi3) * (1 - 6 * t2) +
          psi2 * (9 - 68 * t2) +
          72 * psi * t2 +
          24 * t4);
  final lonTerm4 =
      ((x7 * secLat) / 5040) * (61 + 662 * t2 + 1320 * t4 + 720 * t6);
  final longitude =
      _radians(_originLongitude) + lonTerm1 - lonTerm2 + lonTerm3 - lonTerm4;

  return LatLng(_degrees(latitude), _degrees(longitude));
}
