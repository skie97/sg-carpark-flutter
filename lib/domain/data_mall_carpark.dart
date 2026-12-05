part of 'carpark.dart';

/// Who runs a DataMall carpark. DataMall also lists HDB carparks, but the
/// proxy leaves those out: the app takes HDB data from data.gov.sg.
enum DataMallAgency {
  /// Malls and developments (Orchard, Marina, HarbourFront and others).
  lta('LTA'),

  /// URA public carparks.
  ura('URA');

  const DataMallAgency(this.code);

  /// DataMall's `Agency` value.
  final String code;

  static DataMallAgency? fromCode(String code) {
    for (final agency in values) {
      if (agency.code == code) return agency;
    }
    return null;
  }
}

/// A carpark from LTA DataMall, served by the app's proxy (`proxy/`). DataMall
/// gives a name, an area and free lots, but no totals and no past readings.
final class DataMallCarpark extends Carpark {
  const DataMallCarpark({
    required this.agency,
    required this.dataMallId,
    required this.name,
    required this.area,
    required this.location,
  });

  final DataMallAgency agency;

  /// DataMall's `CarParkID`, unique within an agency only (`1`, `A0007`).
  final String dataMallId;

  /// The development (`Suntec City`) or URA carpark name (`ANGULLIA PARK OFF ST`).
  @override
  final String name;

  /// e.g. `Marina`, `Orchard`; empty for URA carparks.
  final String area;

  @override
  final LatLng location;

  @override
  String get id => '${agency.code}$_idSeparator$dataMallId';

  static const _idSeparator = '-';

  /// Whether [id] names a DataMall carpark rather than an HDB one.
  static bool isDataMallId(String id) => id.contains(_idSeparator);

  @override
  bool operator ==(Object other) =>
      other is DataMallCarpark &&
      other.agency == agency &&
      other.dataMallId == dataMallId &&
      other.name == name &&
      other.area == area &&
      other.location == location;

  @override
  int get hashCode => Object.hash(agency, dataMallId);

  @override
  String toString() => 'DataMallCarpark($id, $name)';
}
