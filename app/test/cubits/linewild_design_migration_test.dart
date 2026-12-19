import 'package:butterfly/cubits/settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _prefs(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a new user gets the Linewild design and the device light or dark '
      'mode', () async {
    final prefs = await _prefs({});
    await migrateLinewildDesign(prefs);
    final settings = ButterflySettings.fromPrefs(prefs);
    expect(settings.design, '');
    expect(settings.theme, ThemeMode.system);
    expect(prefs.getBool(kLinewildDesignCheckedKey), isTrue);
  });

  test('a past user with the default design keeps the device colors', () async {
    final prefs = await _prefs({'locale': 'de'});
    await migrateLinewildDesign(prefs);
    expect(ButterflySettings.fromPrefs(prefs).design, 'System');
  });

  test('a past user who picked a design keeps it', () async {
    final prefs = await _prefs({'design': 'Mint'});
    await migrateLinewildDesign(prefs);
    expect(ButterflySettings.fromPrefs(prefs).design, 'Mint');
  });

  test('the check runs only once', () async {
    final prefs = await _prefs({});
    await migrateLinewildDesign(prefs);
    // Later settings must not turn a new user into a past user.
    await prefs.setString('locale', 'fr');
    await migrateLinewildDesign(prefs);
    expect(ButterflySettings.fromPrefs(prefs).design, '');
  });

  test('a saved light or dark choice is kept', () async {
    final prefs = await _prefs({'theme_mode': 'light'});
    expect(ButterflySettings.fromPrefs(prefs).theme, ThemeMode.light);
  });
}
