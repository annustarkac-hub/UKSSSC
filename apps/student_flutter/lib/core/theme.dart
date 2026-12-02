import 'package:material_ui/material_ui.dart';

/// Calm, restrained Material 3 palette. Devanagari renders with the platform
/// Noto Sans Devanagari font on Android; see README for bundling options.
ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF2E5E8C), brightness: brightness);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    textTheme: Typography.material2021(platform: TargetPlatform.android).black
        .apply(
          bodyColor: brightness == Brightness.dark ? Colors.white : const Color(0xFF1B1B1F),
          displayColor: brightness == Brightness.dark ? Colors.white : const Color(0xFF1B1B1F),
        )
        .copyWith(bodyLarge: const TextStyle(fontSize: 17, height: 1.5), bodyMedium: const TextStyle(fontSize: 15, height: 1.5)),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
    cardTheme: const CardThemeData(margin: EdgeInsets.zero),
  );
}

/// Palette colours chosen for contrast and distinguishable without colour
/// alone (each state also has a distinct shape/icon and a semantics label).
class PaletteColors {
  static const answered = Color(0xFF1B7F3B);
  static const notAnswered = Color(0xFFB3261E);
  static const marked = Color(0xFF6A3FB5);
  static const notVisited = Color(0xFF757575);
}
