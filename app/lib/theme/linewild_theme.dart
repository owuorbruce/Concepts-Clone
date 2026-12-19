import 'package:material_ui/material_ui.dart';

import 'linewild_tokens.dart';

/// Builds the app theme from the Linewild tokens, dark (default) or light.
///
/// Every Material widget the app still uses (dialogs, menus, sheets,
/// switches, sliders, fields, chips, list tiles, the settings pages) is
/// styled here, so no Material default look remains while every feature
/// keeps its own widget and behavior.
ThemeData linewildTheme({
  required bool dark,
  VisualDensity? density,
  bool highContrast = false,
}) {
  final p = dark ? LwPalette.dark : LwPalette.light;
  final background = highContrast
      ? (dark ? const Color(0xFF000000) : const Color(0xFFFFFFFF))
      : p.background;
  final outline = dark ? const Color(0xFF3A424A) : const Color(0xFFC3C9CE);
  final outlineVariant = dark
      ? const Color(0xFF262C32)
      : const Color(0xFFE3E6E9);
  final scheme = ColorScheme(
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: p.accent,
    onPrimary: p.onAccent,
    primaryContainer: dark ? const Color(0xFF1F3317) : const Color(0xFFDDF2D3),
    onPrimaryContainer: p.text,
    primaryFixed: p.accent,
    primaryFixedDim: p.accentTint,
    onPrimaryFixed: p.onAccent,
    onPrimaryFixedVariant: p.onAccent,
    secondary: p.textSecondary,
    onSecondary: p.background,
    secondaryContainer: dark
        ? const Color(0xFF1F3317)
        : const Color(0xFFDDF2D3),
    onSecondaryContainer: p.text,
    tertiary: p.textSecondary,
    onTertiary: p.background,
    tertiaryContainer: p.raised,
    onTertiaryContainer: p.text,
    error: p.danger,
    onError: dark ? LwColors.ink : const Color(0xFFFFFFFF),
    errorContainer: dark ? const Color(0xFF3A1A1A) : const Color(0xFFFDE2E2),
    onErrorContainer: p.text,
    surface: p.surface,
    onSurface: p.text,
    onSurfaceVariant: p.textSecondary,
    surfaceDim: background,
    surfaceBright: p.raised,
    surfaceContainerLowest: background,
    surfaceContainerLow: p.surface,
    surfaceContainer: dark ? const Color(0xFF191F24) : const Color(0xFFF9FAFA),
    surfaceContainerHigh: p.raised,
    surfaceContainerHighest: dark
        ? const Color(0xFF242B31)
        : const Color(0xFFECEEF0),
    outline: outline,
    outlineVariant: outlineVariant,
    shadow: const Color(0xFF000000),
    scrim: p.scrim,
    inverseSurface: p.text,
    onInverseSurface: p.background,
    inversePrimary: dark ? LwColors.greenDeep : LwColors.green,
    surfaceTint: const Color(0x00000000),
  );

  TextStyle body(double size, [FontWeight weight = FontWeight.w400]) =>
      TextStyle(
        fontFamily: LwType.body,
        fontFamilyFallback: LwType.fallback,
        fontSize: size,
        fontWeight: weight,
        color: p.text,
      );
  TextStyle display(double size) => TextStyle(
    fontFamily: LwType.display,
    fontFamilyFallback: LwType.fallback,
    fontSize: size,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    color: p.text,
  );

  final textTheme = TextTheme(
    displayLarge: display(LwType.headline * 2),
    displayMedium: display(LwType.headline * 1.6),
    displaySmall: display(LwType.headline * 1.3),
    headlineLarge: display(LwType.headline),
    headlineMedium: display(LwType.headline),
    headlineSmall: display(LwType.title + 2),
    titleLarge: display(LwType.title),
    titleMedium: body(LwType.bodySize, FontWeight.w500),
    titleSmall: body(LwType.label, FontWeight.w500),
    bodyLarge: body(LwType.bodySize),
    bodyMedium: body(LwType.label),
    bodySmall: body(LwType.caption).copyWith(color: p.textSecondary),
    labelLarge: body(LwType.label, FontWeight.w500),
    labelMedium: body(LwType.caption, FontWeight.w500),
    labelSmall: body(LwType.caption - 1, FontWeight.w500),
  );

  const buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(LwRadii.button)),
  );
  const minButton = Size(64, LwSizes.target);
  final hairline = BorderSide(color: p.hairline);
  final panelShape = RoundedRectangleBorder(
    borderRadius: const BorderRadius.all(Radius.circular(LwRadii.panel)),
    side: hairline,
  );
  final cardShape = RoundedRectangleBorder(
    borderRadius: const BorderRadius.all(Radius.circular(LwRadii.card)),
    side: hairline,
  );
  final hover = p.text.withValues(alpha: 0.06);
  final pressed = p.text.withValues(alpha: 0.10);

  WidgetStateProperty<Color?> overlay(Color base) =>
      WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) {
          return base.withValues(alpha: 0.16);
        }
        if (states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.focused)) {
          return base.withValues(alpha: 0.08);
        }
        return null;
      });

  final primaryButton = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(minButton),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: LwSpace.xl - 4),
    ),
    shape: const WidgetStatePropertyAll(buttonShape),
    elevation: const WidgetStatePropertyAll(0),
    textStyle: WidgetStatePropertyAll(body(15, FontWeight.w600)),
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return p.track;
      if (states.contains(WidgetState.pressed) ||
          states.contains(WidgetState.hovered)) {
        return p.accentTint;
      }
      return p.accent;
    }),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) =>
          states.contains(WidgetState.disabled) ? p.textDisabled : p.onAccent,
    ),
    overlayColor: const WidgetStatePropertyAll(Color(0x00000000)),
    animationDuration: LwMotion.state,
  );
  final secondaryButton = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(minButton),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: LwSpace.xl - 4),
    ),
    shape: WidgetStatePropertyAll(buttonShape.copyWith(side: hairline)),
    side: WidgetStatePropertyAll(hairline),
    elevation: const WidgetStatePropertyAll(0),
    textStyle: WidgetStatePropertyAll(body(15, FontWeight.w500)),
    backgroundColor: WidgetStatePropertyAll(p.raised),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) =>
          states.contains(WidgetState.disabled) ? p.textDisabled : p.text,
    ),
    overlayColor: overlay(p.text),
    animationDuration: LwMotion.state,
  );
  final quietButton = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(minButton),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: LwSpace.l),
    ),
    shape: const WidgetStatePropertyAll(buttonShape),
    textStyle: WidgetStatePropertyAll(body(15, FontWeight.w500)),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) =>
          states.contains(WidgetState.disabled) ? p.textDisabled : p.text,
    ),
    overlayColor: overlay(p.text),
    animationDuration: LwMotion.state,
  );

  final fieldBorder = OutlineInputBorder(
    borderRadius: const BorderRadius.all(Radius.circular(LwRadii.button)),
    borderSide: hairline,
  );
  final inputTheme = InputDecorationTheme(
    filled: true,
    fillColor: p.surface,
    hoverColor: hover,
    border: fieldBorder,
    enabledBorder: fieldBorder,
    disabledBorder: fieldBorder,
    focusedBorder: fieldBorder.copyWith(
      borderSide: BorderSide(color: p.accent, width: 1.5),
    ),
    errorBorder: fieldBorder.copyWith(borderSide: BorderSide(color: p.danger)),
    focusedErrorBorder: fieldBorder.copyWith(
      borderSide: BorderSide(color: p.danger, width: 1.5),
    ),
    labelStyle: body(LwType.label).copyWith(color: p.textSecondary),
    floatingLabelStyle: body(LwType.label).copyWith(color: p.textSecondary),
    hintStyle: body(LwType.label).copyWith(color: p.textSecondary),
    helperStyle: body(LwType.caption).copyWith(color: p.textSecondary),
    prefixIconColor: p.textSecondary,
    suffixIconColor: p.textSecondary,
    contentPadding: const EdgeInsets.symmetric(
      horizontal: LwSpace.m + 2,
      vertical: LwSpace.m,
    ),
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: scheme.brightness,
    visualDensity: density,
    fontFamily: LwType.body,
    fontFamilyFallback: LwType.fallback,
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    scaffoldBackgroundColor: background,
    canvasColor: background,
    cardColor: p.surface,
    dividerColor: p.hairline,
    hoverColor: hover,
    highlightColor: pressed,
    splashColor: pressed,
    focusColor: p.accent.withValues(alpha: 0.24),
    splashFactory: InkRipple.splashFactory,
    iconTheme: IconThemeData(color: p.textSecondary, size: LwSizes.icon),
    primaryIconTheme: IconThemeData(color: p.text, size: LwSizes.icon),
    extensions: [p],
  );

  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      foregroundColor: p.text,
      surfaceTintColor: const Color(0x00000000),
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: display(LwType.title),
      iconTheme: IconThemeData(color: p.textSecondary, size: LwSizes.icon),
      actionsIconTheme: IconThemeData(
        color: p.textSecondary,
        size: LwSizes.icon,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(style: primaryButton),
    elevatedButtonTheme: ElevatedButtonThemeData(style: primaryButton),
    outlinedButtonTheme: OutlinedButtonThemeData(style: secondaryButton),
    textButtonTheme: TextButtonThemeData(style: quietButton),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(
          Size(LwSizes.target, LwSizes.target),
        ),
        iconSize: const WidgetStatePropertyAll(LwSizes.icon),
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return p.textDisabled;
          if (states.contains(WidgetState.selected)) return p.accent;
          return null;
        }),
        overlayColor: overlay(p.text),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.accent,
      foregroundColor: p.onAccent,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(LwRadii.card)),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(44, 40)),
        shape: const WidgetStatePropertyAll(buttonShape),
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? BorderSide(color: p.accent, width: 1.5)
              : hairline,
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? p.accentWash
              : const Color(0x00000000),
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? p.text : p.textSecondary,
        ),
        iconColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? p.accent
              : p.textSecondary,
        ),
      ),
    ),
    toggleButtonsTheme: ToggleButtonsThemeData(
      borderRadius: const BorderRadius.all(Radius.circular(LwRadii.button)),
      borderColor: p.hairline,
      selectedBorderColor: p.accent,
      selectedColor: p.accent,
      fillColor: p.accentWash,
      color: p.textSecondary,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: const Color(0x00000000),
      selectedColor: p.accentWash,
      disabledColor: p.surface,
      checkmarkColor: p.accent,
      deleteIconColor: p.textSecondary,
      labelStyle: body(LwType.label),
      secondaryLabelStyle: body(LwType.label),
      side: WidgetStateBorderSide.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? BorderSide(color: p.accent, width: 1.5)
            : hairline,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(LwRadii.chip)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: LwSpace.s),
      elevation: 0,
      pressElevation: 0,
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return states.contains(WidgetState.disabled)
              ? p.accent.withValues(alpha: 0.4)
              : p.accent;
        }
        return p.track;
      }),
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return p.onAccent;
        return states.contains(WidgetState.disabled)
            ? p.textDisabled
            : p.textSecondary;
      }),
      trackOutlineColor: const WidgetStatePropertyAll(Color(0x00000000)),
      thumbIcon: const WidgetStatePropertyAll(null),
      overlayColor: overlay(p.accent),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? p.accent
            : const Color(0x00000000),
      ),
      checkColor: WidgetStatePropertyAll(p.onAccent),
      side: BorderSide(color: p.textSecondary, width: 1.5),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(4)),
      ),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? p.accent : p.textSecondary,
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: p.accent,
      inactiveTrackColor: p.track,
      thumbColor: p.text,
      overlayColor: p.accent.withValues(alpha: 0.16),
      valueIndicatorColor: p.raised,
      valueIndicatorTextStyle: body(LwType.caption),
      trackHeight: 4,
      activeTickMarkColor: p.onAccent,
      inactiveTickMarkColor: p.textSecondary,
      // ignore: deprecated_member_use
      year2023: false,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: p.accent,
      linearTrackColor: p.track,
      circularTrackColor: p.track,
      // ignore: deprecated_member_use
      year2023: false,
    ),
    inputDecorationTheme: inputTheme,
    dropdownMenuTheme: DropdownMenuThemeData(
      inputDecorationTheme: inputTheme,
      textStyle: body(LwType.label),
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(p.raised),
        surfaceTintColor: const WidgetStatePropertyAll(Color(0x00000000)),
        shape: WidgetStatePropertyAll(cardShape),
        elevation: const WidgetStatePropertyAll(0),
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.accent,
      selectionColor: p.accent.withValues(alpha: 0.3),
      selectionHandleColor: p.accent,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.raised,
      surfaceTintColor: const Color(0x00000000),
      elevation: 0,
      shape: panelShape,
      barrierColor: p.scrim,
      titleTextStyle: display(22),
      contentTextStyle: body(LwType.label).copyWith(color: p.textSecondary),
      insetPadding: const EdgeInsets.all(LwSpace.xl),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.raised,
      modalBackgroundColor: p.raised,
      surfaceTintColor: const Color(0x00000000),
      elevation: 0,
      modalElevation: 0,
      showDragHandle: false,
      dragHandleColor: p.track,
      modalBarrierColor: p.scrim,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(LwRadii.panel),
        ),
        side: hairline,
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.raised,
      surfaceTintColor: const Color(0x00000000),
      elevation: 0,
      shape: cardShape,
      textStyle: body(LwType.label),
      labelTextStyle: WidgetStatePropertyAll(body(LwType.label)),
      iconColor: p.textSecondary,
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(p.raised),
        surfaceTintColor: const WidgetStatePropertyAll(Color(0x00000000)),
        shape: WidgetStatePropertyAll(cardShape),
        elevation: const WidgetStatePropertyAll(0),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: LwSpace.xs),
        ),
      ),
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(64, LwSizes.target)),
        textStyle: WidgetStatePropertyAll(body(LwType.label)),
        foregroundColor: WidgetStatePropertyAll(p.text),
        iconColor: WidgetStatePropertyAll(p.textSecondary),
        overlayColor: overlay(p.text),
      ),
    ),
    menuBarTheme: MenuBarThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(p.raised),
        surfaceTintColor: const WidgetStatePropertyAll(Color(0x00000000)),
        elevation: const WidgetStatePropertyAll(0),
      ),
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      surfaceTintColor: const Color(0x00000000),
      elevation: 0,
      shape: cardShape,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: p.textSecondary,
      textColor: p.text,
      selectedColor: p.text,
      selectedTileColor: p.accentWash,
      titleTextStyle: body(LwType.bodySize - 1),
      subtitleTextStyle: body(13).copyWith(color: p.textSecondary),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(LwRadii.button)),
      ),
      minVerticalPadding: LwSpace.s,
    ),
    expansionTileTheme: ExpansionTileThemeData(
      iconColor: p.textSecondary,
      collapsedIconColor: p.textSecondary,
      textColor: p.text,
      collapsedTextColor: p.text,
      shape: const Border(),
      collapsedShape: const Border(),
    ),
    dividerTheme: DividerThemeData(color: p.hairline, thickness: 1, space: 1),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: dark ? p.raised : LwColors.raised,
        borderRadius: const BorderRadius.all(Radius.circular(8)),
        border: Border.all(color: LwColors.hairline),
      ),
      textStyle: body(LwType.caption).copyWith(color: LwColors.text),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: dark ? p.raised : LwColors.raised,
      contentTextStyle: body(LwType.label).copyWith(color: LwColors.text),
      actionTextColor: LwColors.green,
      elevation: 0,
      behavior: SnackBarBehavior.floating,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(LwRadii.card)),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      tabAlignment: TabAlignment.center,
      labelColor: p.text,
      unselectedLabelColor: p.textSecondary,
      indicatorColor: p.accent,
      dividerColor: p.hairline,
      labelStyle: body(LwType.label, FontWeight.w500),
      unselectedLabelStyle: body(LwType.label),
      overlayColor: overlay(p.text),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: p.surface,
      indicatorColor: p.accentWash,
      selectedIconTheme: IconThemeData(color: p.accent, size: LwSizes.icon),
      unselectedIconTheme: IconThemeData(
        color: p.textSecondary,
        size: LwSizes.icon,
      ),
      selectedLabelTextStyle: body(LwType.caption, FontWeight.w500),
      unselectedLabelTextStyle: body(LwType.caption)
          .copyWith(color: p.textSecondary),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: const Color(0x00000000),
      indicatorColor: p.accentWash,
      elevation: 0,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? p.accent
              : p.textSecondary,
        ),
      ),
    ),
    navigationDrawerTheme: NavigationDrawerThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: const Color(0x00000000),
      indicatorColor: p.accentWash,
      elevation: 0,
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: const Color(0x00000000),
      elevation: 0,
    ),
    badgeTheme: BadgeThemeData(
      backgroundColor: p.accent,
      textColor: p.onAccent,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(
        p.textSecondary.withValues(alpha: 0.4),
      ),
      radius: const Radius.circular(LwRadii.pill),
    ),
    searchBarTheme: SearchBarThemeData(
      backgroundColor: WidgetStatePropertyAll(p.surface),
      surfaceTintColor: const WidgetStatePropertyAll(Color(0x00000000)),
      elevation: const WidgetStatePropertyAll(0),
      side: WidgetStatePropertyAll(hairline),
      shape: const WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(LwRadii.button)),
        ),
      ),
      textStyle: WidgetStatePropertyAll(body(15)),
      hintStyle: WidgetStatePropertyAll(
        body(15).copyWith(color: p.textSecondary),
      ),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: p.raised,
      shape: panelShape,
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: p.raised,
      surfaceTintColor: const Color(0x00000000),
      shape: panelShape,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(),
  );
}
