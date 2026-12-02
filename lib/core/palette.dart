/// Colours from HDB's blue parking signage, plus the availability colours
/// used for pins and free-lot numerals. Light values are from the brief;
/// dark values are lightened so they keep contrast on a dark surface.
library;

import 'package:material_ui/material_ui.dart';

import '../domain/lots.dart';

abstract final class SignageColours {
  static const blue = Color(0xFF0B4EA2);
  static const ink = Color(0xFF0F1B2D);
  static const muted = Color(0xFF5B6573);
  static const surface = Color(0xFFF5F7F9);
  static const filling = Color(0xFFC2410C);
  static const blueTint = Color(0xFFE3EEFB);
  static const fillingTint = Color(0xFFFDE8DC);
}

@immutable
class CarparkPalette extends ThemeExtension<CarparkPalette> {
  const CarparkPalette({
    required this.plenty,
    required this.low,
    required this.full,
    required this.plentyTint,
    required this.lowTint,
    required this.muted,
  });

  static const light = CarparkPalette(
    plenty: SignageColours.blue,
    low: SignageColours.filling,
    full: SignageColours.muted,
    plentyTint: SignageColours.blueTint,
    lowTint: SignageColours.fillingTint,
    muted: SignageColours.muted,
  );

  static const dark = CarparkPalette(
    plenty: Color(0xFF8AB8F5),
    low: Color(0xFFF59A6B),
    full: Color(0xFF9AA4B2),
    plentyTint: Color(0xFF14304F),
    lowTint: Color(0xFF4A2414),
    muted: Color(0xFF9AA4B2),
  );

  final Color plenty;
  final Color low;
  final Color full;
  final Color plentyTint;
  final Color lowTint;
  final Color muted;

  Color forLevel(AvailabilityLevel level) => switch (level) {
    AvailabilityLevel.plenty => plenty,
    AvailabilityLevel.low => low,
    AvailabilityLevel.full || AvailabilityLevel.unknown => full,
  };

  static CarparkPalette of(BuildContext context) =>
      Theme.of(context).extension<CarparkPalette>()!;

  @override
  CarparkPalette copyWith() => this;

  @override
  CarparkPalette lerp(CarparkPalette? other, double t) =>
      t < 0.5 ? this : (other ?? this);
}
