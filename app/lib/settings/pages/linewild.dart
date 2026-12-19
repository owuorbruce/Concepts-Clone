part of '../home.dart';

/// The same page under a Linewild group name, optionally with sections and
/// subpages from other pages merged in. Settings keep their ids and their
/// depth, so nothing takes more taps than before.
SettingsLeapPage<ButterflySettings> _group(
  SettingsLeapPage<ButterflySettings> page, {
  required String Function(BuildContext) displayName,
  IconData? icon,
  Map<String, SettingsLeapSection<ButterflySettings>> before = const {},
  Map<String, SettingsLeapSection<ButterflySettings>> after = const {},
  Map<String, SettingsLeapPage<ButterflySettings>> children = const {},
}) => SettingsLeapPage<ButterflySettings>(
  displayName: displayName,
  description: page.description,
  descriptionBuilder: page.descriptionBuilder,
  help: page.help,
  hintBuilder: page.hintBuilder,
  icon: icon ?? page.icon,
  keywords: page.keywords,
  keywordsBuilder: page.keywordsBuilder,
  enabled: page.enabled,
  sections: {...before, ...page.sections, ...after},
  children: {...page.children, ...children},
  actionsBuilder: page.actionsBuilder,
  onReset: page.onReset,
  floatingActionButtonBuilder: page.floatingActionButtonBuilder,
  appBarBuilder: page.appBarBuilder,
  builder: page.builder,
);

/// Drawing: pen, touch, mouse and keyboard input, palm rejection (stylus
/// only), pressure and gestures.
final _drawingSettingsPage = _group(
  _inputsSettingsPage,
  displayName: (context) => AppLocalizations.of(context).linewildDrawingGroup,
  icon: PhosphorIconsLight.pencilSimple,
);

/// Canvas: zoom, rotation, navigation and the editor interface.
final _canvasSettingsPage = _group(
  _viewSettingsPage,
  displayName: (context) => AppLocalizations.of(context).linewildCanvas,
  icon: PhosphorIconsLight.frameCorners,
);

/// Files: storage location, autosave, import and export defaults. The
/// behaviors have their own group after it.
final _filesSettingsPage = _group(
  _dataSettingsPage,
  displayName: (context) => AppLocalizations.of(context).files,
  icon: PhosphorIconsLight.folder,
);

/// Appearance: theme, design, language and "Reduce effects".
final _appearanceSettingsPage = _group(
  _personalizationSettingsPage,
  displayName: (context) => AppLocalizations.of(context).linewildAppearance,
  icon: PhosphorIconsLight.palette,
  after: {
    'effects': SettingsLeapSection(
      settings: [
        SettingsLeapCustomSetting(
          displayName: (context) =>
              AppLocalizations.of(context).linewildReduceEffects,
          builder: (context, state) => const _ReduceEffectsSetting(),
        ),
      ],
    ),
  },
);

/// About: version, updates, links, credits and the welcome.
final _aboutSettingsPage = _group(
  _generalSettingsPage,
  displayName: (context) => AppLocalizations.of(context).linewildAbout,
  icon: PhosphorIconsLight.info,
  after: {
    'welcome': SettingsLeapSection(
      settings: [
        SettingsLeapActionSetting(
          displayName: (context) =>
              AppLocalizations.of(context).linewildShowWelcome,
          icon: PhosphorIconsLight.handWaving,
          onTap: (context) => showLinewildWelcome(context),
        ),
      ],
    ),
  },
);

/// Wheel: the tool wheel's own layout (wheel or bar, size, position).
final _wheelSettingsPage = SettingsLeapPage<ButterflySettings>(
  displayName: (context) => AppLocalizations.of(context).linewildWheel,
  icon: PhosphorIconsLight.circleDashed,
  appBarBuilder: _butterflyAppBar,
  sections: {
    'layout': SettingsLeapSection(
      settings: [
        SettingsLeapCustomSetting(
          displayName: (context) => AppLocalizations.of(context).linewildWheel,
          builder: (context, state) => const _WheelLayoutSettings(),
        ),
      ],
    ),
  },
);

class _ReduceEffectsSetting extends StatelessWidget {
  const _ReduceEffectsSetting();

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: LwEffects.reduce,
      builder: (context, reduce, _) => SwitchListTile(
        key: const ValueKey('linewild-reduce-effects'),
        title: Text(loc.linewildReduceEffects),
        subtitle: Text(
          LwEffects.automatic.value
              ? loc.linewildReduceEffectsAuto
              : loc.linewildReduceEffectsDescription,
        ),
        value: reduce,
        onChanged: (value) => LwEffects.set(value),
      ),
    );
  }
}

/// Wheel or bar, size and position; the editor reads them when it opens.
class _WheelLayoutSettings extends StatefulWidget {
  const _WheelLayoutSettings();

  @override
  State<_WheelLayoutSettings> createState() => _WheelLayoutSettingsState();
}

class _WheelLayoutSettingsState extends State<_WheelLayoutSettings> {
  ToolWheelLayout? _layout;

  @override
  void initState() {
    super.initState();
    loadToolWheelLayout().then((layout) {
      if (mounted) setState(() => _layout = layout);
    });
  }

  void _save(ToolWheelLayout layout, {bool reset = false}) {
    setState(() => _layout = layout);
    applyToolWheelSettings(layout, reset: reset);
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final layout = _layout;
    if (layout == null) return const SizedBox(height: 56);
    final diameter = layout.diameter ?? kToolWheelDefaultDiameter;
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        SwitchListTile(
          key: const ValueKey('linewild-wheel-bar'),
          title: Text(loc.linewildWheelAsBar),
          value: layout.mode == ToolWheelMode.bar,
          onChanged: (bar) => _save(
            layout.copyWith(
              mode: bar ? ToolWheelMode.bar : ToolWheelMode.wheel,
            ),
          ),
        ),
        ListTile(
          title: Text(loc.linewildWheelSize),
          subtitle: Slider(
            key: const ValueKey('linewild-wheel-size'),
            value: diameter,
            min: kToolWheelMinDiameter,
            max: kToolWheelMaxDiameter,
            onChanged: (value) =>
                setState(() => _layout = layout.copyWith(diameter: value)),
            onChangeEnd: (value) => _save(layout.copyWith(diameter: value)),
          ),
        ),
        ListTile(
          key: const ValueKey('linewild-wheel-reset'),
          leading: const PhosphorIcon(PhosphorIconsLight.arrowCounterClockwise),
          title: Text(loc.linewildWheelReset),
          onTap: () => _save(
            ToolWheelLayout(
              mode: layout.mode,
              collapsed: false,
              diameter: layout.diameter,
            ),
            reset: true,
          ),
        ),
      ],
    );
  }
}
