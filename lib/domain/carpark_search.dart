/// Matches a search query against HDB carpark numbers and addresses, and
/// DataMall carpark names and areas.
library;

import 'package:latlong2/latlong.dart';

import 'carpark.dart';

enum SearchMode { all, street, carparkNumber }

/// Carparks matching [query] under [mode].
///
/// - Carpark number: case-insensitive **prefix** match on HDB numbers (`BE1`
///   → BE1, BE12, BE14), exact match first, then shorter numbers, then
///   alphabetical. DataMall ids mean nothing to people, so they never match.
/// - Street: case-insensitive **substring** match on the HDB address, or a
///   DataMall carpark's name and area (`suntec`, `orchard`), with runs of
///   whitespace collapsed, ordered nearest first when [near] is given (a
///   street spans many carparks, and the closest is what the user wants),
///   otherwise by name.
/// - All: number matches first, then street matches not already listed.
///
/// A blank query matches nothing.
List<Carpark> searchCarparks(
  Iterable<Carpark> carparks,
  String query,
  SearchMode mode, {
  LatLng? near,
}) {
  final needle = _normalise(query);
  if (needle.isEmpty) return const [];

  final byNumber = mode == SearchMode.street
      ? <CarparkInfo>[]
      : (carparks
            .whereType<CarparkInfo>()
            .where((c) => c.number.toUpperCase().startsWith(needle))
            .toList()
          ..sort((a, b) {
            final exact =
                (b.number.toUpperCase() == needle ? 1 : 0) -
                (a.number.toUpperCase() == needle ? 1 : 0);
            if (exact != 0) return exact;
            final length = a.number.length - b.number.length;
            return length != 0 ? length : a.number.compareTo(b.number);
          }));

  if (mode == SearchMode.carparkNumber) return byNumber;

  final listed = {for (final c in byNumber) c.id};
  final byStreet =
      carparks
          .where(
            (c) =>
                !listed.contains(c.id) &&
                _normalise(_placeText(c)).contains(needle),
          )
          .toList()
        ..sort(
          near == null
              ? (a, b) => a.name.compareTo(b.name)
              : (a, b) => _distance(
                  near,
                  a.location,
                ).compareTo(_distance(near, b.location)),
        );

  return [...byNumber, ...byStreet];
}

/// What a street search looks in.
String _placeText(Carpark carpark) => switch (carpark) {
  CarparkInfo(:final address) => address,
  DataMallCarpark(:final name, :final area) => '$name $area',
};

const _distance = Distance();

String _normalise(String text) =>
    text.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
