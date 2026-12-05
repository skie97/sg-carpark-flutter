import 'package:flutter_test/flutter_test.dart';
import 'package:hdb_carpark/domain/live_snapshot.dart';
import 'package:hdb_carpark/domain/lots.dart';
import 'package:hdb_carpark/domain/nearby_alternative.dart';
import 'package:latlong2/latlong.dart';

import 'carpark_fixtures.dart';

LiveAvailability _car(String number, int available, int total) =>
    LiveAvailability(
      carparkNumber: number,
      lots: {LotType.car: LotCount(available: available, total: total)},
      updatedAt: DateTime.utc(2026, 12, 2, 12),
    );

void main() {
  // ~111 m per 0.001° of latitude near the equator.
  final target = carpark('T1', location: const LatLng(1.35, 103.9));
  final nearFull = carpark('N1', location: const LatLng(1.351, 103.9));
  final nearPlenty = carpark('N2', location: const LatLng(1.352, 103.9));
  final farPlenty = carpark('F1', location: const LatLng(1.37, 103.9));

  final snapshot = LiveSnapshot(
    takenAt: DateTime.utc(2026, 12, 2, 12),
    availability: {
      'T1': _car('T1', 2, 100),
      'N1': _car('N1', 0, 100),
      'N2': _car('N2', 50, 100),
      'F1': _car('F1', 90, 100),
    },
  );

  test('should_suggest_nearest_carpark_with_plenty_of_car_lots', () {
    final alternative = nearbyAlternative(
      target: target,
      candidates: [target, nearFull, nearPlenty, farPlenty],
      availabilityOf: snapshot.availabilityOf,
    );

    expect(alternative!.carpark.id, 'N2');
    expect(alternative.distanceMetres, closeTo(222, 2));
  });

  test('should_suggest_nothing_when_none_within_radius', () {
    final alternative = nearbyAlternative(
      target: target,
      candidates: [target, nearFull, farPlenty],
      availabilityOf: snapshot.availabilityOf,
    );

    expect(alternative, isNull);
  });

  test('should_suggest_a_datamall_carpark_with_thirty_or_more_free_lots', () {
    final mall = dataMallCarpark('1', location: const LatLng(1.3505, 103.9));
    final mallLive = LiveAvailability(
      carparkNumber: mall.id,
      lots: {LotType.car: const LotCount.freeOnly(30)},
      updatedAt: DateTime.utc(2026, 12, 2, 12),
    );

    final alternative = nearbyAlternative(
      target: target,
      candidates: [target, nearPlenty, mall],
      availabilityOf: (id) => id == mall.id ? mallLive : snapshot.availabilityOf(id),
    );

    expect(alternative!.carpark, mall);
  });
}
