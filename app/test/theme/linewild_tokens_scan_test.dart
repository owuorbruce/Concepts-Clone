import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Hex literals of the Linewild green and ink colors, as Dart `Color(0x…)`
/// values or `#…` strings. They belong in lib/theme/ only.
final _tokenHex = RegExp(
  r'(0x[0-9a-f]{2}(6efc1e|bbfb87|2e8a12|0b0e11|151a1f|1e242a)|#(6efc1e|bbfb87|2e8a12|0b0e11|151a1f|1e242a))',
  caseSensitive: false,
);

/// Files whose LwPanel may pass `glass: true`: the editor sidebar, the
/// Brush Library panel and the Objects panel (both through
/// LinewildGlassPanel in style.dart).
const _glassFiles = {'lib/views/amaze/dock.dart', 'lib/views/amaze/style.dart'};

/// Widgets that may be wrapped in LinewildGlassPanel.
const _glassPanelUsers = {
  'lib/views/amaze/brush_library.dart',
  'lib/views/amaze/objects/object_library.dart',
};

Iterable<File> _dartFiles() =>
    Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));

String _relative(File file) => file.path.replaceAll(r'\', '/');

bool _inTheme(String path) => path.startsWith('lib/theme/');

void main() {
  test('no file outside lib/theme hard-codes the green or ink colors', () {
    final offenders = <String>[];
    for (final file in _dartFiles()) {
      final path = _relative(file);
      if (_inTheme(path) || path.contains('/generated/')) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (_tokenHex.hasMatch(lines[i])) offenders.add('$path:${i + 1}');
      }
    }
    expect(offenders, isEmpty);
  });

  test('BackdropFilter is built only by LwPanel, and glass is used only by '
      'the sidebar, the Brush Library and the Objects panel', () {
    final backdrop = <String>[];
    final glass = <String>[];
    final glassPanel = <String>[];
    for (final file in _dartFiles()) {
      final path = _relative(file);
      final text = file.readAsStringSync();
      if (text.contains('BackdropFilter(') &&
          path != 'lib/theme/components/lw_panel.dart') {
        backdrop.add(path);
      }
      if (!_inTheme(path) &&
          RegExp(r'glass:\s*true').hasMatch(text) &&
          !_glassFiles.contains(path)) {
        glass.add(path);
      }
      if (text.contains('LinewildGlassPanel(') &&
          path != 'lib/views/amaze/style.dart' &&
          !_glassPanelUsers.contains(path)) {
        glassPanel.add(path);
      }
    }
    expect(backdrop, isEmpty, reason: 'BackdropFilter outside LwPanel');
    expect(glass, isEmpty, reason: 'glass: true outside the allowed panels');
    expect(glassPanel, isEmpty, reason: 'LinewildGlassPanel misused');
  });
}
