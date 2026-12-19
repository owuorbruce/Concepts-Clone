import 'package:butterfly/cubits/settings.dart';
import 'package:butterfly/settings/home.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:settings_leap/settings_leap.dart';

/// Every setting reachable from [pages], with the number of pages opened to
/// reach it (its depth below the settings list).
Map<SettingsLeapSetting<ButterflySettings>, int> _settings(
  Iterable<SettingsLeapPage<ButterflySettings>> pages, [
  int depth = 1,
]) {
  final result = <SettingsLeapSetting<ButterflySettings>, int>{};
  for (final page in pages) {
    for (final section in page.sections.values) {
      for (final setting in section.settings) {
        result[setting] = depth;
      }
    }
    result.addAll(_settings(page.children.values, depth + 1));
  }
  return result;
}

String _key(SettingsLeapSetting<ButterflySettings> setting) {
  final id = (setting as dynamic).id as String?;
  return id ?? setting.runtimeType.toString();
}

void main() {
  test('the Linewild groups are in order', () {
    expect(settingsTree.pages.keys.take(7), [
      'drawing',
      'wheel',
      'canvas',
      'files',
      'behaviors',
      'appearance',
      'about',
    ]);
  });

  test('every setting that existed before is still reachable, in no more '
      'pages than before', () {
    final before = _settings(settingsPagesBeforeLinewild);
    final after = _settings(settingsTree.pages.values);
    // The keys, for the record.
    final beforeKeys = before.keys.map(_key).toList()..sort();
    final afterKeys = after.keys.map(_key).toList()..sort();
    printOnFailure('before (${beforeKeys.length}): $beforeKeys');
    printOnFailure('after (${afterKeys.length}): $afterKeys');
    for (final entry in before.entries) {
      expect(
        after.containsKey(entry.key),
        isTrue,
        reason: '${_key(entry.key)} is no longer reachable',
      );
      expect(
        after[entry.key]! <= entry.value,
        isTrue,
        reason: '${_key(entry.key)} moved deeper',
      );
    }
    expect(afterKeys.length, greaterThan(beforeKeys.length));
  });
}
