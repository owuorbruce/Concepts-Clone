import 'package:butterfly/views/amaze/wheel_prefs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    toolWheelSettingsChanges.value = null;
  });

  test(
    'a change in Settings → Wheel is saved and told to an open editor',
    () async {
      await saveToolWheelLayout(
        const ToolWheelLayout(position: Offset(0.2, 0.3), diameter: 300),
      );
      await applyToolWheelSettings(
        const ToolWheelLayout(
          mode: ToolWheelMode.bar,
          position: Offset(0.2, 0.3),
          diameter: 260,
        ),
      );
      final change = toolWheelSettingsChanges.value;
      expect(change, isNotNull);
      expect(change!.reset, isFalse);
      expect(change.layout.mode, ToolWheelMode.bar);
      final saved = await loadToolWheelLayout();
      expect(saved.mode, ToolWheelMode.bar);
      expect(saved.diameter, 260);
      expect(saved.position, const Offset(0.2, 0.3));
    },
  );

  test('reset moves the wheel back to its place and keeps its size', () async {
    await saveToolWheelLayout(
      const ToolWheelLayout(position: Offset(0.2, 0.3), diameter: 300),
    );
    await applyToolWheelSettings(
      const ToolWheelLayout(diameter: 300),
      reset: true,
    );
    expect(toolWheelSettingsChanges.value!.reset, isTrue);
    final saved = await loadToolWheelLayout();
    expect(saved.position, isNull);
    expect(saved.diameter, 300);
  });
}
