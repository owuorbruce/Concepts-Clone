import 'dart:io';

import 'package:butterfly/api/links.dart';
import 'package:flutter_test/flutter_test.dart';

/// GitHub's anchor for a Markdown heading.
String _anchor(String heading) => heading
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9 -]'), '')
    .replaceAll(' ', '-');

void main() {
  final readme = File('../README.md').readAsStringSync();
  final anchors = {
    for (final match in RegExp(
      r'^#{2,3} (.+)$',
      multiLine: true,
    ).allMatches(readme))
      _anchor(match.group(1)!.trim()),
  };

  test('every help topic opens a README section that exists', () {
    const topics = [
      ['intro'],
      ['migrating'],
      ['tools', 'pen'],
      ['utilities'],
      ['pages'],
      ['layers'],
      ['areas'],
      ['waypoints'],
      ['storage'],
      ['add'],
      ['exporting'],
      ['templates'],
      ['background'],
      ['pack'],
      ['shortcuts'],
      ['collaboration'],
    ];
    for (final topic in topics) {
      final uri = linewildHelpUri(topic);
      expect(uri.fragment, isNot('help'), reason: '$topic has no section');
      expect(anchors, contains(uri.fragment), reason: '$topic → $uri');
    }
  });

  test('an unknown topic opens the Help section', () {
    expect(linewildHelpUri(['unknown']).fragment, 'help');
    expect(linewildHelpUri([]).fragment, 'help');
    expect(anchors, contains('help'));
  });
}
