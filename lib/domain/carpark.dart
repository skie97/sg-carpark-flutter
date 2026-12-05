/// A carpark the app can show: an HDB carpark from data.gov.sg, or a mall,
/// development or URA carpark from LTA DataMall (through the app's proxy).
library;

import 'package:latlong2/latlong.dart';

part 'carpark_info.dart';
part 'data_mall_carpark.dart';

sealed class Carpark {
  const Carpark();

  /// Unique across both sources, and the key for live lots, saved carparks
  /// and routes: the HDB carpark number (`BE12`), or the DataMall agency and
  /// id (`LTA-1`, `URA-A0007`). HDB numbers are letters and digits only, so
  /// the two never clash.
  String get id;

  /// What lists and titles show: the HDB address, or the DataMall name.
  String get name;

  LatLng get location;
}
