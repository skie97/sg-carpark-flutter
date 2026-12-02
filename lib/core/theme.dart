import 'package:material_ui/material_ui.dart';

import 'palette.dart';

/// Body text family.
const bodyFontFamily = 'Barlow';

/// Numbers, headings and carpark codes.
const condensedFontFamily = 'Barlow Semi Condensed';

/// The app theme for [brightness]; dark mode follows the system.
ThemeData buildTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: SignageColours.blue,
    brightness: brightness,
  ).copyWith(
    primary: isDark ? CarparkPalette.dark.plenty : SignageColours.blue,
    onPrimary: isDark ? SignageColours.ink : Colors.white,
    surface: isDark ? const Color(0xFF0F1722) : SignageColours.surface,
    onSurface: isDark ? const Color(0xFFE6EAF0) : SignageColours.ink,
    onSurfaceVariant: isDark ? CarparkPalette.dark.muted : SignageColours.muted,
  );

  final base = ThemeData(
    colorScheme: scheme,
    brightness: brightness,
    fontFamily: bodyFontFamily,
    scaffoldBackgroundColor: scheme.surface,
    // Keeps every tappable at least 48 dp, above the brief's 44 px floor.
    materialTapTargetSize: MaterialTapTargetSize.padded,
  );

  TextStyle? condensed(TextStyle? style) => style?.copyWith(
    fontFamily: condensedFontFamily,
    fontWeight: FontWeight.w700,
  );

  final text = base.textTheme;
  return base.copyWith(
    textTheme: text.copyWith(
      displayLarge: condensed(text.displayLarge),
      displayMedium: condensed(text.displayMedium),
      displaySmall: condensed(text.displaySmall),
      headlineLarge: condensed(text.headlineLarge),
      headlineMedium: condensed(text.headlineMedium),
      headlineSmall: condensed(text.headlineSmall),
      titleLarge: condensed(text.titleLarge),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: isDark ? const Color(0xFF172231) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    extensions: [isDark ? CarparkPalette.dark : CarparkPalette.light],
  );
}
