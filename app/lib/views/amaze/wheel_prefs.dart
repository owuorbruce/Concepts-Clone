import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'wheel_geometry.dart';

/// How the tool controls are shown.
enum ToolWheelMode { wheel, bar }

/// Layout of the tool wheel that is kept between editor sessions.
@immutable
class ToolWheelLayout {
  const ToolWheelLayout({
    this.mode = ToolWheelMode.wheel,
    this.position,
    this.collapsed = false,
    this.diameter,
  });

  final ToolWheelMode mode;

  /// Position of the wheel as a fraction of the free space, or null for the
  /// default corner.
  final Offset? position;

  final bool collapsed;

  /// Diameter of the expanded wheel, or null for the default size.
  final double? diameter;

  ToolWheelLayout copyWith({
    ToolWheelMode? mode,
    Offset? position,
    bool? collapsed,
    double? diameter,
  }) {
    return ToolWheelLayout(
      mode: mode ?? this.mode,
      position: position ?? this.position,
      collapsed: collapsed ?? this.collapsed,
      diameter: diameter ?? this.diameter,
    );
  }
}

/// Clamps [diameter] to the supported wheel sizes.
double clampToolWheelDiameter(double diameter) {
  return diameter.clamp(kToolWheelMinDiameter, kToolWheelMaxDiameter);
}

const _modeKey = 'amaze.toolWheel.mode';
const _xKey = 'amaze.toolWheel.x';
const _yKey = 'amaze.toolWheel.y';
const _collapsedKey = 'amaze.toolWheel.collapsed';
const _diameterKey = 'amaze.toolWheel.diameter';

/// Loads the saved tool wheel layout.
Future<ToolWheelLayout> loadToolWheelLayout() async {
  final prefs = await SharedPreferences.getInstance();
  final mode = prefs.getString(_modeKey) == ToolWheelMode.bar.name
      ? ToolWheelMode.bar
      : ToolWheelMode.wheel;
  final x = prefs.getDouble(_xKey);
  final y = prefs.getDouble(_yKey);
  final diameter = prefs.getDouble(_diameterKey);
  return ToolWheelLayout(
    mode: mode,
    position: x == null || y == null ? null : Offset(x, y),
    collapsed: prefs.getBool(_collapsedKey) ?? false,
    diameter: diameter == null ? null : clampToolWheelDiameter(diameter),
  );
}

/// Saves the tool wheel layout.
Future<void> saveToolWheelLayout(ToolWheelLayout layout) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_modeKey, layout.mode.name);
  await prefs.setBool(_collapsedKey, layout.collapsed);
  final diameter = layout.diameter;
  if (diameter != null) await prefs.setDouble(_diameterKey, diameter);
  final position = layout.position;
  if (position == null) return;
  await prefs.setDouble(_xKey, position.dx);
  await prefs.setDouble(_yKey, position.dy);
}

/// A change made in Settings → Wheel; [reset] puts the wheel back in its
/// default place.
typedef ToolWheelSettingsChange = ({ToolWheelLayout layout, bool reset});

/// The last change made in Settings → Wheel, so an open editor applies it
/// right away.
final toolWheelSettingsChanges = ValueNotifier<ToolWheelSettingsChange?>(null);

/// Saves a layout chosen in Settings → Wheel and tells an open editor.
Future<void> applyToolWheelSettings(
  ToolWheelLayout layout, {
  bool reset = false,
}) async {
  if (reset) {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_xKey);
    await prefs.remove(_yKey);
  }
  await saveToolWheelLayout(layout);
  toolWheelSettingsChanges.value = (layout: layout, reset: reset);
}

const _toolOptionsKey = 'amaze.shell.toolOptions';
const _zoomKey = 'amaze.shell.zoom';

/// Which optional editor panels the dock has turned on.
typedef AmazePanels = ({bool toolOptions, bool zoom});

/// Loads which optional panels are shown. Both start hidden.
Future<AmazePanels> loadAmazePanels() async {
  final prefs = await SharedPreferences.getInstance();
  return (
    toolOptions: prefs.getBool(_toolOptionsKey) ?? false,
    zoom: prefs.getBool(_zoomKey) ?? false,
  );
}

/// Saves which optional panels are shown.
Future<void> saveAmazePanels(AmazePanels panels) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_toolOptionsKey, panels.toolOptions);
  await prefs.setBool(_zoomKey, panels.zoom);
}
