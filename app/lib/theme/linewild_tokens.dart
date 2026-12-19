import 'package:material_ui/material_ui.dart';

/// Linewild design tokens: the only place colors, radii, spacing, type sizes
/// and durations are defined. Colors are sampled from the Linewild icon.
///
/// Green marks only what the user is doing: the active tool, the selected
/// slot or tile, the chosen color, a primary button and focus. Everything
/// else is ink, charcoal glass and neutral text.
abstract final class LwColors {
  /// Canvas surround and app background.
  static const ink = Color(0xFF0B0E11);

  /// Cards and sidebars on the ink background.
  static const surface = Color(0xFF151A1F);

  /// Raised surfaces (panels, sheets, dialogs) before [raisedOpacity].
  static const raised = Color(0xFF1E242A);

  /// Opacity of [raised] on panels that float over the canvas.
  static const raisedOpacity = 0.92;

  /// Tracks of switches and sliders, inactive dots.
  static const track = Color(0xFF2A3138);

  /// Hairline borders: white at 8%.
  static const hairline = Color(0x14FFFFFF);

  static const text = Color(0xFFF2F4F5);
  static const textSecondary = Color(0xFF9AA3AB);
  static const textDisabled = Color(0xFF5C656D);

  /// Active and accent.
  static const green = Color(0xFF6EFC1E);

  /// Hover and pressed.
  static const greenTint = Color(0xFFBBFB87);

  /// Green text and icons on light backgrounds (≥ 4.5:1 on white).
  static const greenDeep = Color(0xFF2E8A12);

  static const danger = Color(0xFFFF5C5C);

  /// Background of selected items: green at 12–14%.
  static const greenWash = Color(0x246EFC1E);

  /// Dimming behind dialogs.
  static const scrim = Color(0x99050709);

  // Light theme surfaces.
  static const lightBackground = Color(0xFFF4F5F6);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightRaised = Color(0xFFFFFFFF);
  static const lightTrack = Color(0xFFDDE1E4);
  static const lightHairline = Color(0x1A0B0E11);
  static const lightText = Color(0xFF0B0E11);
  static const lightTextSecondary = Color(0xFF59626A);
  static const lightTextDisabled = Color(0xFF9AA3AB);
  static const lightGreenWash = Color(0x1F2E8A12);
  static const lightDanger = Color(0xFFC62828);
}

abstract final class LwRadii {
  static const panel = 18.0;
  static const card = 14.0;
  static const button = 10.0;
  static const chip = 10.0;
  static const pill = 999.0;
}

/// Spacing on a 4 px grid.
abstract final class LwSpace {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

abstract final class LwType {
  /// Titles and the wordmark.
  static const display = 'Space Grotesk';

  /// Everything else.
  static const body = 'Inter';

  static const fallback = ['Noto Sans Arabic', 'Roboto'];

  static const caption = 12.0;
  static const label = 14.0;
  static const bodySize = 16.0;
  static const title = 20.0;
  static const headline = 28.0;
}

abstract final class LwMotion {
  /// State changes (hover, selection, toggles).
  static const state = Duration(milliseconds: 120);

  /// Panels and sheets opening.
  static const panel = Duration(milliseconds: 200);

  static const curve = Curves.easeOut;
}

abstract final class LwSizes {
  /// Minimum touch target and icon button size.
  static const target = 44.0;
  static const icon = 22.0;

  /// Width of the active-tool bar in the sidebar.
  static const activeBar = 3.0;

  /// Upper bound for BackdropFilter blur (sigma).
  static const maxBlur = 12.0;
}

/// Theme-dependent token values, so components work in dark and light.
@immutable
class LwPalette extends ThemeExtension<LwPalette> {
  const LwPalette({
    required this.background,
    required this.surface,
    required this.raised,
    required this.track,
    required this.hairline,
    required this.text,
    required this.textSecondary,
    required this.textDisabled,
    required this.accent,
    required this.accentTint,
    required this.onAccent,
    required this.accentWash,
    required this.danger,
    required this.scrim,
  });

  static const dark = LwPalette(
    background: LwColors.ink,
    surface: LwColors.surface,
    raised: LwColors.raised,
    track: LwColors.track,
    hairline: LwColors.hairline,
    text: LwColors.text,
    textSecondary: LwColors.textSecondary,
    textDisabled: LwColors.textDisabled,
    accent: LwColors.green,
    accentTint: LwColors.greenTint,
    onAccent: LwColors.ink,
    accentWash: LwColors.greenWash,
    danger: LwColors.danger,
    scrim: LwColors.scrim,
  );

  static const light = LwPalette(
    background: LwColors.lightBackground,
    surface: LwColors.lightSurface,
    raised: LwColors.lightRaised,
    track: LwColors.lightTrack,
    hairline: LwColors.lightHairline,
    text: LwColors.lightText,
    textSecondary: LwColors.lightTextSecondary,
    textDisabled: LwColors.lightTextDisabled,
    accent: LwColors.greenDeep,
    accentTint: LwColors.green,
    onAccent: LwColors.lightSurface,
    accentWash: LwColors.lightGreenWash,
    danger: LwColors.lightDanger,
    scrim: LwColors.scrim,
  );

  final Color background;
  final Color surface;
  final Color raised;
  final Color track;
  final Color hairline;
  final Color text;
  final Color textSecondary;
  final Color textDisabled;
  final Color accent;
  final Color accentTint;
  final Color onAccent;
  final Color accentWash;
  final Color danger;
  final Color scrim;

  /// [raised] at the panel opacity, for panels over the canvas.
  Color get panel => raised.withValues(alpha: LwColors.raisedOpacity);

  /// The palette of [context]; falls back to the brightness default so
  /// components also render under a plain Material theme (tests, the
  /// classic editor).
  static LwPalette of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<LwPalette>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  @override
  LwPalette copyWith({Color? accent}) => LwPalette(
    background: background,
    surface: surface,
    raised: raised,
    track: track,
    hairline: hairline,
    text: text,
    textSecondary: textSecondary,
    textDisabled: textDisabled,
    accent: accent ?? this.accent,
    accentTint: accentTint,
    onAccent: onAccent,
    accentWash: accentWash,
    danger: danger,
    scrim: scrim,
  );

  @override
  LwPalette lerp(LwPalette? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return LwPalette(
      background: l(background, other.background),
      surface: l(surface, other.surface),
      raised: l(raised, other.raised),
      track: l(track, other.track),
      hairline: l(hairline, other.hairline),
      text: l(text, other.text),
      textSecondary: l(textSecondary, other.textSecondary),
      textDisabled: l(textDisabled, other.textDisabled),
      accent: l(accent, other.accent),
      accentTint: l(accentTint, other.accentTint),
      onAccent: l(onAccent, other.onAccent),
      accentWash: l(accentWash, other.accentWash),
      danger: l(danger, other.danger),
      scrim: l(scrim, other.scrim),
    );
  }
}
