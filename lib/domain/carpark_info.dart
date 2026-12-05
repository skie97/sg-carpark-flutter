part of 'carpark.dart';

/// Static information about one HDB carpark, from the bundled
/// `assets/carparks.json` (built by `tool/build_carparks_json.dart` from the
/// HDB Carpark Information dataset, with coordinates already in WGS84).
final class CarparkInfo extends Carpark {
  const CarparkInfo({
    required this.number,
    required this.address,
    required this.location,
    required this.carparkType,
    required this.parkingSystem,
    required this.shortTermParking,
    required this.freeParking,
    required this.nightParking,
    required this.decks,
    required this.gantryHeightMetres,
    required this.hasBasement,
  });

  /// The carpark number, e.g. `BE12`; joins to the live feed's `carpark_number`.
  final String number;
  final String address;
  @override
  final LatLng location;

  @override
  String get id => number;

  @override
  String get name => address;

  /// Free-text fields shown as-is, e.g. `MULTI-STOREY CAR PARK`, `WHOLE DAY`,
  /// `SUN & PH FR 7AM-10.30PM`.
  final String carparkType;
  final String parkingSystem;
  final String shortTermParking;
  final String freeParking;
  final String nightParking;

  final int? decks;

  /// Null when the dataset gives no height (it uses 0 for surface carparks).
  final double? gantryHeightMetres;
  final bool hasBasement;

  bool get offersFreeParking => freeParking.toUpperCase() != 'NO';
  bool get offersNightParking => nightParking.toUpperCase() == 'YES';

  /// Parses one record of the bundled asset. Throws [FormatException] when the
  /// number or coordinates are missing; the other fields fall back to empty.
  factory CarparkInfo.fromAssetJson(Map<String, dynamic> json) {
    final number = json['car_park_no'];
    final lat = json['lat'];
    final lng = json['lng'];
    if (number is! String || lat is! num || lng is! num) {
      throw FormatException('carpark record without number or coordinates', json);
    }
    String text(String key) => '${json[key] ?? ''}'.trim();
    final gantry = double.tryParse(text('gantry_height'));
    return CarparkInfo(
      number: number,
      address: text('address'),
      location: LatLng(lat.toDouble(), lng.toDouble()),
      carparkType: text('car_park_type'),
      parkingSystem: text('type_of_parking_system'),
      shortTermParking: text('short_term_parking'),
      freeParking: text('free_parking'),
      nightParking: text('night_parking'),
      decks: int.tryParse(text('car_park_decks')),
      gantryHeightMetres: gantry == null || gantry <= 0 ? null : gantry,
      hasBasement: text('car_park_basement').toUpperCase() == 'Y',
    );
  }

  Map<String, dynamic> toAssetJson() => {
    'car_park_no': number,
    'address': address,
    'lat': location.latitude,
    'lng': location.longitude,
    'car_park_type': carparkType,
    'type_of_parking_system': parkingSystem,
    'short_term_parking': shortTermParking,
    'free_parking': freeParking,
    'night_parking': nightParking,
    'car_park_decks': decks?.toString() ?? '',
    'gantry_height': gantryHeightMetres?.toString() ?? '',
    'car_park_basement': hasBasement ? 'Y' : 'N',
  };

  @override
  bool operator ==(Object other) =>
      other is CarparkInfo &&
      other.number == number &&
      other.address == address &&
      other.location == location &&
      other.carparkType == carparkType &&
      other.parkingSystem == parkingSystem &&
      other.shortTermParking == shortTermParking &&
      other.freeParking == freeParking &&
      other.nightParking == nightParking &&
      other.decks == decks &&
      other.gantryHeightMetres == gantryHeightMetres &&
      other.hasBasement == hasBasement;

  @override
  int get hashCode => number.hashCode;
}
