import 'package:material_ui/material_ui.dart';

/// Holds the theme the app used before Linewild, for the tool wheel only.
///
/// The owner keeps the wheel's design exactly as it was (layout, colors,
/// wedges, color picker), so the wheel and its own popups read their colors
/// from this theme instead of the Linewild tokens. Where no
/// [LegacyWheelTheme] is provided (tests, embedders), the wheel uses the
/// ambient theme, as it always did.
class LegacyWheelTheme extends InheritedWidget {
  const LegacyWheelTheme({
    super.key,
    required this.light,
    required this.dark,
    required super.child,
  });

  final ThemeData light;
  final ThemeData dark;

  /// The pre-Linewild theme matching the current brightness, or null.
  static ThemeData? maybeOf(BuildContext context) {
    final legacy = context
        .dependOnInheritedWidgetOfExactType<LegacyWheelTheme>();
    if (legacy == null) return null;
    return Theme.of(context).brightness == Brightness.dark
        ? legacy.dark
        : legacy.light;
  }

  /// The theme the wheel draws with: the provided pre-Linewild theme, or
  /// the ambient theme where none is provided (tests, embedders).
  static ThemeData resolve(BuildContext context) =>
      maybeOf(context) ?? Theme.of(context);

  @override
  bool updateShouldNotify(LegacyWheelTheme oldWidget) =>
      light != oldWidget.light || dark != oldWidget.dark;
}
