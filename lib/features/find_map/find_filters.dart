/// The Find screen's filter chips: which lot type to show, and which
/// carparks to hide.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/carpark.dart';
import '../../domain/live_snapshot.dart';
import '../../domain/lots.dart';

class FindFilters {
  const FindFilters({
    this.lotType = LotType.car,
    this.availableOnly = false,
    this.freeParking = false,
    this.nightParking = false,
  });

  /// Pins count and colour this lot type (car unless the user picks another).
  final LotType lotType;
  final bool availableOnly;
  final bool freeParking;
  final bool nightParking;

  LotCount? countFor(LiveAvailability? live) => live?.lots[lotType];

  /// Whether a carpark shows on the map and in the nearest list.
  /// With no live reading a carpark still shows (greyed) unless
  /// [availableOnly] is on or a non-car lot type is selected. DataMall says
  /// nothing about free or night parking, so its carparks hide when either
  /// of those filters is on.
  bool matches(Carpark carpark, LiveAvailability? live) {
    final (offersFree, offersNight) = switch (carpark) {
      CarparkInfo() => (carpark.offersFreeParking, carpark.offersNightParking),
      DataMallCarpark() => (false, false),
    };
    if (freeParking && !offersFree) return false;
    if (nightParking && !offersNight) return false;
    final count = countFor(live);
    if (lotType != LotType.car && count == null) return false;
    if (availableOnly) {
      final level = AvailabilityLevel.of(count);
      if (level == AvailabilityLevel.full || level == AvailabilityLevel.unknown) {
        return false;
      }
    }
    return true;
  }

  FindFilters copyWith({
    LotType? lotType,
    bool? availableOnly,
    bool? freeParking,
    bool? nightParking,
  }) => FindFilters(
    lotType: lotType ?? this.lotType,
    availableOnly: availableOnly ?? this.availableOnly,
    freeParking: freeParking ?? this.freeParking,
    nightParking: nightParking ?? this.nightParking,
  );
}

class FindFiltersNotifier extends Notifier<FindFilters> {
  @override
  FindFilters build() => const FindFilters();

  void change(FindFilters filters) => state = filters;
}

final findFiltersProvider = NotifierProvider<FindFiltersNotifier, FindFilters>(
  FindFiltersNotifier.new,
);
