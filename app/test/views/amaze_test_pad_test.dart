import 'dart:ui' as ui;

import 'package:butterfly/brushes/brush_registry.dart';
import 'package:butterfly/src/generated/i18n/app_localizations.dart';
import 'package:butterfly/views/amaze/library.dart';
import 'package:butterfly/views/amaze/test_pad.dart';
import 'package:butterfly_api/butterfly_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Alpha (0–255) at [at] of [painter] drawn on a [size] canvas.
Future<int> _alphaAt(CustomPainter painter, Size size, Offset at) async {
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), size);
  final image = await recorder.endRecording().toImage(
    size.width.toInt(),
    size.height.toInt(),
  );
  final bytes = (await image.toByteData())!;
  final index = (at.dy.toInt() * size.width.toInt() + at.dx.toInt()) * 4;
  return bytes.getUint8(index + 3);
}

void main() {
  test('every library entry and tool family has a non-empty explanation', () {
    final loc = lookupAppLocalizations(const Locale('en'));
    for (final entry in LibraryEntry.values) {
      final text = libraryExplanation(loc, entry: entry);
      expect(text.trim(), isNotEmpty, reason: entry.name);
      expect(firstSentence(text).trim(), isNotEmpty, reason: entry.name);
    }
    for (final family in ToolFamily.values) {
      final text = libraryExplanation(loc, family: family);
      expect(text.trim(), isNotEmpty, reason: family.name);
    }
  });

  test('every tool family gets a live preview or its explanation', () {
    for (final family in ToolFamily.values) {
      for (final tool in family.variants) {
        // Never empty: either a sandbox kind or the info text.
        expect(PadKind.values, contains(padKindOf(tool, null)));
      }
    }
    expect(padKindOf(Tool.hand(), null), PadKind.info);
    expect(padKindOf(Tool.eraser(), null), PadKind.eraser);
    expect(padKindOf(Tool.pen(), null), PadKind.brush);
  });

  testWidgets('a mask test stroke lowers the band\'s alpha', (tester) async {
    await tester.runAsync(loadBrushRegistry);
    for (final entry in [LibraryEntry.hardMask, LibraryEntry.softMask]) {
      final brush = entry.brushDefinition!;
      final property = PenProperty(
        brush: brush.id,
        brushVersion: brush.version,
        strokeWidth: 30,
      );
      const size = Size(400, 140);
      final center = BrushPadPainter.bandRect(size).center;
      BrushPadPainter painter(List<PadStroke> strokes) => BrushPadPainter(
        property: property,
        mask: true,
        bandColor: const Color(0xFF1E88E5),
        strokes: strokes,
      );
      final before = await tester.runAsync(
        () => _alphaAt(painter([]), size, center),
      );
      final stroke = PadStroke([
        for (var i = 0; i <= 20; i++)
          PathPoint(center.dx - 60 + i * 6, center.dy, 1, null, null, i * 14),
      ]);
      final after = await tester.runAsync(
        () => _alphaAt(painter([stroke]), size, center),
      );
      expect(before, greaterThan(100), reason: entry.name);
      expect(after, lessThan(before!), reason: entry.name);
    }
  });
}
