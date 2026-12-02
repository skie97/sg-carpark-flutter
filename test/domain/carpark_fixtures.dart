import 'package:hdb_carpark/domain/carpark_info.dart';
import 'package:latlong2/latlong.dart';

CarparkInfo carpark(
  String number, {
  String address = 'BLK 1 SOMEWHERE',
  LatLng location = const LatLng(1.35, 103.9),
}) => CarparkInfo(
  number: number,
  address: address,
  location: location,
  carparkType: 'MULTI-STOREY CAR PARK',
  parkingSystem: 'ELECTRONIC PARKING',
  shortTermParking: 'WHOLE DAY',
  freeParking: 'NO',
  nightParking: 'YES',
  decks: 5,
  gantryHeightMetres: 2.1,
  hasBasement: false,
);
