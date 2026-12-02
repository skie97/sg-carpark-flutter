/// Matches a search query against carpark numbers and street addresses.
library;

import 'package:latlong2/latlong.dart';

import 'carpark_info.dart';

enum SearchMode { all, street, carparkNumber }

/// Carparks matching [query] under [mode].
///
/// - Carpark number: case-insensitive **prefix** match (`BE1` → BE1, BE12,
///   BE14), exact match first, then shorter numbers, then alphabetical.
/// - Street: case-insensitive **substring** match on the address, with runs of
///   whitespace collapsed, ordered nearest first when [near] is given (a
///   street spans many carparks, and the closest is what the user wants),
///   otherwise by address.
/// - All: number matches first, then street matches not already listed.
///
/// A blank query matches nothing.
List<CarparkInfo> searchCarparks(
  Iterable<CarparkInfo> carparks,
  String query,
  SearchMode mode, {
  LatLng? near,
}) {
  final needle = _normalise(query);
  if (needle.isEmpty) return const [];

  final byNumber = mode == SearchMode.street
      ? <CarparkInfo>[]
      : (carparks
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

  final listed = {for (final c in byNumber) c.number};
  final byStreet =
      carparks
          .where(
            (c) =>
                !listed.contains(c.number) &&
                _normalise(c.address).contains(needle),
          )
          .toList()
        ..sort(
          near == null
              ? (a, b) => a.address.compareTo(b.address)
              : (a, b) => _distance(
                  near,
                  a.location,
                ).compareTo(_distance(near, b.location)),
        );

  return [...byNumber, ...byStreet];
}

const _distance = Distance();

String _normalise(String text) =>
    text.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
