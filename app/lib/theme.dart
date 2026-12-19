import 'package:butterfly/theme/linewild_theme.dart';
import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:material_ui/material_ui.dart';

// aMaze teal and amber.
const kClassicFirstColor = Color(0xFF0B8F84);
const kClassicSecondColor = Color(0xFFE0A526);
const kClassicThemePrimary = kClassicFirstColor;
const kClassicThemeSecondary = kClassicSecondColor;
const kClassicTheme = FlexSchemeColor(
  primary: kClassicThemePrimary,
  secondary: kClassicThemeSecondary,
);
const kClassicThemeData = FlexSchemeData(
  name: '',
  description: '',
  light: kClassicTheme,
  dark: kClassicTheme,
);

const EdgeInsets settingsCardMargin = .all(8);
const EdgeInsets settingsCardPadding = .all(16);
const EdgeInsets settingsCardTitlePadding = .only(left: 12, top: 8, right: 12);

/// Name of the default design. The empty name ('Classic' before Linewild)
/// maps to the Linewild theme, so existing settings keep the default look.
const kLinewildDesign = '';

/// The design that follows the device's colors (Android 12+ dynamic
/// color), as the empty design did before Linewild.
/// Keep in step with `_systemDesign` in cubits/settings.dart.
const kSystemDesign = 'System';

final _linewildThemes = <(bool, VisualDensity?, bool), ThemeData>{};

/// The app theme for the design [name]: Linewild for the default design,
/// otherwise the named FlexColor scheme the user picked in Appearance.
ThemeData getThemeData(
  String name,
  bool dark, [
  VisualDensity? density,
  ColorScheme? overridden,
  bool highContrast = false,
]) {
  if (name == kLinewildDesign) {
    // Built once per variant: handlers ask for the scheme while drawing.
    return _linewildThemes.putIfAbsent(
      (dark, density, highContrast),
      () => linewildTheme(
        dark: dark,
        density: density,
        highContrast: highContrast,
      ),
    );
  }
  if (name == kSystemDesign) {
    return getLegacyThemeData('', dark, density, overridden, highContrast);
  }
  return getLegacyThemeData(name, dark, density, overridden, highContrast);
}

/// The theme the app used before Linewild. The tool wheel keeps it, so its
/// look does not change; other designs from Appearance still use it too.
ThemeData getLegacyThemeData(
  String name,
  bool dark, [
  VisualDensity? density,
  ColorScheme? overridden,
  bool highContrast = false,
]) {
  final color = getFlexThemeColor(name, dark);
  final override = overridden != null && name.isEmpty;
  ThemeData theme;
  if (dark) {
    theme = FlexThemeData.dark(
      colors: override ? null : color,
      colorScheme: override ? overridden : null,
      useMaterial3: true,
      appBarElevation: 2,
      fontFamily: 'Comfortaa',
      visualDensity: density,
      darkIsTrueBlack: highContrast,
      fontFamilyFallback: ['Noto Sans Arabic', 'Roboto'],
    );
  } else {
    theme = FlexThemeData.light(
      colors: override ? null : color,
      colorScheme: override ? overridden : null,
      useMaterial3: true,
      appBarElevation: 0.5,
      fontFamily: 'Comfortaa',
      visualDensity: density,
      lightIsWhite: highContrast,
      fontFamilyFallback: ['Noto Sans Arabic', 'Roboto'],
    );
  }
  return theme.copyWith(
    tabBarTheme: const TabBarThemeData(tabAlignment: TabAlignment.center),
    dropdownMenuTheme: DropdownMenuThemeData(
      inputDecorationTheme: defaultDropdownInputDecorationTheme(),
    ),
    sliderTheme: theme.sliderTheme.copyWith(year2023: false),
    progressIndicatorTheme: theme.progressIndicatorTheme.copyWith(
      year2023: false,
    ),
  );
}

InputDecorationTheme defaultDropdownInputDecorationTheme() {
  return const InputDecorationTheme(filled: true);
}

FlexSchemeColor getFlexThemeColor(String name, bool dark) {
  final color = FlexColor.schemesList.firstWhere(
    (scheme) => scheme.name == name,
    orElse: () => kClassicThemeData,
  );
  if (dark) return color.dark;
  return color.light;
}

List<String> getThemes() {
  return ['Classic', ...FlexColor.schemesList.map((e) => e.name)];
}
