import 'dart:math';
import 'dart:ui' show PointMode;

import 'package:butterfly/theme.dart';
import 'package:butterfly/theme/components/components.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A canvas with 2,000 strokes, moved by [offset] like a pan.
class _Canvas extends CustomPainter {
  _Canvas(this.offset);

  final Offset offset;
  static final _strokes = List.generate(2000, (i) {
    final random = Random(i);
    final start = Offset(
      random.nextDouble() * 1600,
      random.nextDouble() * 1000,
    );
    return [
      for (var j = 0; j < 12; j++) start + Offset(j * 6.0, sin(j / 2) * 10),
    ];
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(offset.dx, offset.dy);
    final paint = Paint()
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (final stroke in _strokes) {
      canvas.drawPoints(PointMode.polygon, stroke, paint);
    }
  }

  @override
  bool shouldRepaint(_Canvas oldDelegate) => oldDelegate.offset != offset;
}

/// Average time of [frames] pan frames with the glass sidebar and library
/// open, in microseconds.
Future<double> _panFrames(WidgetTester tester, {required int frames}) async {
  final offset = ValueNotifier(Offset.zero);
  await tester.pumpWidget(
    MaterialApp(
      theme: getThemeData('', true),
      home: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: ValueListenableBuilder<Offset>(
                valueListenable: offset,
                builder: (context, value, _) =>
                    CustomPaint(painter: _Canvas(value)),
              ),
            ),
          ),
          Positioned(
            left: 16,
            top: 140,
            width: 60,
            height: 420,
            child: LwPanel(glass: true, child: const SizedBox.expand()),
          ),
          Positioned(
            left: 92,
            top: 76,
            width: 392,
            height: 640,
            child: LwPanel(glass: true, child: const SizedBox.expand()),
          ),
        ],
      ),
    ),
  );
  final watch = Stopwatch()..start();
  for (var i = 0; i < frames; i++) {
    offset.value = Offset(i * 3.0, i * 2.0);
    await tester.pump(const Duration(milliseconds: 16));
  }
  watch.stop();
  return watch.elapsedMicroseconds / frames;
}

void main() {
  testWidgets('panning under the glass sidebar and Brush Library costs '
      'about the same as with Reduce effects', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() => LwEffects.reduce.value = false);

    // Warm up both variants once.
    LwEffects.reduce.value = false;
    await _panFrames(tester, frames: 10);
    LwEffects.reduce.value = true;
    await _panFrames(tester, frames: 10);

    LwEffects.reduce.value = false;
    final glass = await _panFrames(tester, frames: 120);
    LwEffects.reduce.value = true;
    final opaque = await _panFrames(tester, frames: 120);
    debugPrint(
      'Pan frame (build, layout, paint; no GPU raster in tests): '
      'glass ${(glass / 1000).toStringAsFixed(2)} ms, '
      'reduced ${(opaque / 1000).toStringAsFixed(2)} ms',
    );
    // The canvas sits in its own layer, so the panels add no repaint work;
    // allow generous noise for debug-mode timing.
    expect(glass, lessThan(opaque * 1.5 + 2000));
    expect(glass / 1000, lessThan(kDebugMode ? 30 : 8));
  });
}
