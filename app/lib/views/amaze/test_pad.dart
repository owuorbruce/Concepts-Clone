import 'dart:math';

import 'package:butterfly/renderers/renderer.dart';
import 'package:butterfly/src/generated/i18n/app_localizations.dart';
import 'package:butterfly/theme/linewild_tokens.dart';
import 'package:butterfly_api/butterfly_api.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_leap/material_leap.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import 'icons.dart';
import 'library.dart';

/// Height of the Brush Library's preview strip when the panel has room.
const kLibraryStripHeight = 140.0;

/// The strip's height in a panel [panelHeight] tall: 140 px from 780 px up;
/// on shorter panels it shrinks toward the earlier 72 px, so the library
/// list below never gets shorter than it was and no tile needs a scroll it
/// did not need before.
double libraryStripHeight(double panelHeight) {
  if (!panelHeight.isFinite) return kLibraryStripHeight;
  return (72 + (panelHeight - 712)).clamp(72.0, kLibraryStripHeight);
}

/// What the preview strip does for a library selection.
enum PadKind {
  /// Draw with the brush or pen through the real engine.
  brush,
  select,
  slice,
  nudge,
  eraser,
  shapes,
  polygon,
  straightedge,
  text,
  pattern,
  eyedropper,
  laser,
  rotate,
  zoom,

  /// No reasonable preview: the tool's icon and the first sentence of its
  /// explanation.
  info,
}

/// The strip's behavior for [tool] (picked from [entry]).
PadKind padKindOf(Tool? tool, LibraryEntry? entry) {
  if (tool == null) return PadKind.info;
  if (tool is PenTool) return PadKind.brush;
  if (tool is CanvasActionTool) {
    return switch (tool.kind) {
      CanvasActionKind.rotate => PadKind.rotate,
      CanvasActionKind.zoom => PadKind.zoom,
      CanvasActionKind.nudge => PadKind.nudge,
      CanvasActionKind.slice => PadKind.slice,
    };
  }
  if (entry == LibraryEntry.lasso) return PadKind.select;
  return switch (ToolFamily.ofTool(tool)) {
    ToolFamily.select => PadKind.select,
    ToolFamily.eraser => PadKind.eraser,
    ToolFamily.shapes => PadKind.shapes,
    ToolFamily.polygon => PadKind.polygon,
    ToolFamily.straightedge => PadKind.straightedge,
    ToolFamily.text => PadKind.text,
    ToolFamily.patternFill => PadKind.pattern,
    ToolFamily.eyedropper => PadKind.eyedropper,
    ToolFamily.laserPointer => PadKind.laser,
    ToolFamily.classicPen => PadKind.brush,
    _ => PadKind.info,
  };
}

/// What [entry] or [family] does, how to use it and what matters, in 2–4
/// plain sentences. Every library entry and tool family has one.
String libraryExplanation(
  AppLocalizations loc, {
  LibraryEntry? entry,
  ToolFamily? family,
}) {
  if (entry != null) {
    return switch (entry) {
      LibraryEntry.pen => loc.amazeExplainPen,
      LibraryEntry.fountain => loc.amazeExplainFountain,
      LibraryEntry.dynamicPen => loc.amazeExplainDynamicPen,
      LibraryEntry.fixedWidth => loc.amazeExplainFixedWidth,
      LibraryEntry.wire => loc.amazeExplainWire,
      LibraryEntry.softPencil => loc.amazeExplainSoftPencil,
      LibraryEntry.hardPencil => loc.amazeExplainHardPencil,
      LibraryEntry.marker => loc.amazeExplainMarker,
      LibraryEntry.watercolor => loc.amazeExplainWatercolor,
      LibraryEntry.airbrush => loc.amazeExplainAirbrush,
      LibraryEntry.fill => loc.amazeExplainFill,
      LibraryEntry.dotted => loc.amazeExplainDotted,
      LibraryEntry.lasso => loc.amazeExplainLasso,
      LibraryEntry.nudge => loc.amazeExplainNudge,
      LibraryEntry.slice => loc.amazeExplainSlice,
      LibraryEntry.hardMask => loc.amazeExplainHardMask,
      LibraryEntry.softMask => loc.amazeExplainSoftMask,
      LibraryEntry.text => loc.amazeExplainText,
      LibraryEntry.pan => loc.amazeExplainPan,
      LibraryEntry.rotate => loc.amazeExplainRotate,
      LibraryEntry.zoom => loc.amazeExplainZoom,
      LibraryEntry.tilingPatterns => loc.amazeExplainTilingPatterns,
      LibraryEntry.waterful => loc.amazeExplainWaterful,
      LibraryEntry.crosshatching => loc.amazeExplainCrosshatching,
      LibraryEntry.inkBlot => loc.amazeExplainInkBlot,
    };
  }
  return switch (family) {
    ToolFamily.select => loc.amazeExplainSelect,
    ToolFamily.eraser => loc.amazeExplainEraser,
    ToolFamily.shapes => loc.amazeExplainShapes,
    ToolFamily.polygon => loc.amazeExplainPolygon,
    ToolFamily.text => loc.amazeExplainText,
    ToolFamily.classicPen => loc.amazeExplainClassicPen,
    ToolFamily.stamp => loc.amazeExplainStamp,
    ToolFamily.patternFill => loc.amazeExplainPatternFill,
    ToolFamily.table => loc.amazeExplainTable,
    ToolFamily.barcode => loc.amazeExplainBarcode,
    ToolFamily.straightedge => loc.amazeExplainStraightedge,
    ToolFamily.grid => loc.amazeExplainGrid,
    ToolFamily.insertSpace => loc.amazeExplainInsertSpace,
    ToolFamily.artboard => loc.amazeExplainArtboard,
    ToolFamily.wall => loc.amazeExplainWall,
    ToolFamily.laserPointer => loc.amazeExplainLaserPointer,
    ToolFamily.presentation => loc.amazeExplainPresentation,
    ToolFamily.hand => loc.amazeExplainHand,
    ToolFamily.eyedropper => loc.amazeExplainEyedropper,
    ToolFamily.fullScreen => loc.amazeExplainFullScreen,
    ToolFamily.collections => loc.amazeExplainCollections,
    null => loc.amazeExplainPen,
  };
}

/// The first sentence of [text].
String firstSentence(String text) {
  final end = text.indexOf(RegExp(r'[.!?](\s|$)'));
  return end < 0 ? text : text.substring(0, end + 1);
}

/// Draws a pen stroke through the real engine, as the document does.
void paintEngineStroke(Canvas canvas, PenElement element) {
  final renderer = PenRenderer(element);
  canvas.save();
  final origin = renderer.localOrigin;
  canvas.translate(origin.dx, origin.dy);
  renderer.buildLocal(canvas);
  canvas.restore();
  renderer.dispose();
}

/// The test pad's own strokes and items. Nothing here reaches the document
/// or its undo history; a new selection starts a new pad.
class PadStroke {
  PadStroke(this.points);

  final List<PathPoint> points;
}

/// Paints the brush test pad: for a mask, the colored band first, then
/// the strokes in one layer so the mask hides or fades the band.
class BrushPadPainter extends CustomPainter {
  BrushPadPainter({
    required this.property,
    required this.mask,
    required this.bandColor,
    required this.strokes,
    this.pixelRatio = 1,
    super.repaint,
  });

  final PenProperty property;
  final bool mask;
  final Color bandColor;
  final List<PadStroke> strokes;
  final double pixelRatio;

  /// The band's rectangle in a strip of [size].
  static Rect bandRect(Size size) => Rect.fromLTWH(
    size.width * .06,
    size.height * .3,
    size.width * .88,
    size.height * .4,
  );

  @override
  void paint(Canvas canvas, Size size) {
    canvas.saveLayer(Offset.zero & size, Paint());
    if (mask) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(bandRect(size), const Radius.circular(8)),
        Paint()..color = bandColor.withValues(alpha: 0.6),
      );
    }
    final zoom = max(pixelRatio, 1.0);
    var i = 0;
    for (final stroke in strokes) {
      if (stroke.points.isEmpty) continue;
      paintEngineStroke(
        canvas,
        PenElement(
          id: 'pad:${i++}',
          zoom: zoom,
          points: stroke.points,
          property: property.copyWith(
            strokeWidth: property.strokeWidth.clamp(1.0, size.height * .4),
          ),
        ),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(BrushPadPainter oldDelegate) => true;
}

/// The Brush Library's preview strip: a test pad for brushes, masks and
/// pens, a live sandbox for tools where one is reasonable, or the tool's
/// icon and first sentence. Give it a key per selection so changing the
/// selection clears it.
class LibraryTestPad extends StatefulWidget {
  const LibraryTestPad({
    super.key,
    required this.tool,
    required this.entry,
    required this.sample,
    this.mask = false,
    this.ink = const Color(0xFF262626),
    this.onPickColor,
  });

  final Tool? tool;
  final LibraryEntry? entry;

  /// The engine-drawn sample shown before anything is drawn.
  final Widget sample;

  /// Whether the brush is a mask.
  final bool mask;
  final Color ink;

  /// Called when the user confirms a color in the eyedropper sandbox.
  final ValueChanged<SRGBColor>? onPickColor;

  @override
  State<LibraryTestPad> createState() => LibraryTestPadState();
}

class LibraryTestPadState extends State<LibraryTestPad>
    with SingleTickerProviderStateMixin {
  final strokes = <PadStroke>[];
  final _repaint = ValueNotifier(0);
  late final PadKind kind = padKindOf(widget.tool, widget.entry);
  late final _Sandbox _sandbox = _Sandbox(kind, widget.tool, widget.ink);
  Ticker? _ticker;

  /// Whether anything was drawn or changed on the pad.
  bool get touched => strokes.isNotEmpty || _sandbox.touched;

  @override
  void initState() {
    super.initState();
    if (kind == PadKind.laser) {
      _ticker = createTicker((_) {
        if (_sandbox.trailAlive) _repaint.value++;
      })..start();
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void clear() {
    setState(() {
      strokes.clear();
      _sandbox.reset();
    });
  }

  double _pressure(PointerEvent event) {
    if (event.kind == PointerDeviceKind.stylus ||
        event.kind == PointerDeviceKind.invertedStylus) {
      final range = event.pressureMax - event.pressureMin;
      if (range > 0) return ((event.pressure - event.pressureMin) / range);
    }
    return 0.5;
  }

  PathPoint _point(PointerEvent event) => PathPoint(
    event.localPosition.dx,
    event.localPosition.dy,
    _pressure(event),
    event.tilt,
    event.orientation,
    event.timeStamp.inMilliseconds,
  );

  void _down(PointerDownEvent event) {
    if (kind == PadKind.brush) {
      setState(() => strokes.add(PadStroke([_point(event)])));
    } else {
      setState(() => _sandbox.down(event.localPosition, context.size!));
    }
  }

  void _move(PointerMoveEvent event) {
    if (kind == PadKind.brush) {
      if (strokes.isEmpty) return;
      strokes.last.points.add(_point(event));
      _repaint.value++;
    } else {
      _sandbox.move(event.localPosition, context.size!);
      _repaint.value++;
    }
  }

  void _up(PointerEvent event) {
    if (kind == PadKind.brush) {
      _repaint.value++;
    } else {
      setState(() => _sandbox.up(event.localPosition, context.size!));
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    if (kind == PadKind.info) {
      final tool = widget.tool;
      final family = tool == null ? null : ToolFamily.ofTool(tool);
      final text = tool == null
          ? null
          : firstSentence(
              libraryExplanation(loc, entry: widget.entry, family: family),
            );
      return Padding(
        key: const ValueKey('amaze-library-strip-info'),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: [
            if (tool != null)
              AmazeIcon(amazeToolIcon(tool), size: 36, color: widget.ink)
            else
              PhosphorIcon(
                PhosphorIconsLight.plus,
                size: 32,
                color: widget.ink.withValues(alpha: 0.5),
              ),
            if (text != null) ...[
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 14,
                    color: widget.ink,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }
    final tool = widget.tool;
    final Widget canvas;
    if (kind == PadKind.brush && tool is PenTool) {
      canvas = Stack(
        fit: StackFit.expand,
        children: [
          if (strokes.isEmpty) widget.sample,
          CustomPaint(
            key: const ValueKey('amaze-library-pad-canvas'),
            painter: BrushPadPainter(
              property: tool.property,
              mask: widget.mask,
              bandColor: widget.mask && strokes.isNotEmpty
                  ? tool.property.paint.previewColor.toColor().withValues(
                      alpha: 1,
                    )
                  : const Color(0x00000000),
              strokes: strokes,
              pixelRatio: MediaQuery.devicePixelRatioOf(context),
              repaint: _repaint,
            ),
          ),
        ],
      );
    } else {
      canvas = CustomPaint(
        key: const ValueKey('amaze-library-pad-canvas'),
        painter: _SandboxPainter(_sandbox, loc, repaint: _repaint),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        Listener(
          key: const ValueKey('amaze-library-pad'),
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          // Claims drags so the panel and canvas below do not scroll.
          child: GestureDetector(
            onPanStart: (_) {},
            onPanUpdate: (_) {},
            child: canvas,
          ),
        ),
        if (kind == PadKind.eyedropper && _sandbox.pending != null)
          Positioned(
            right: 8,
            bottom: 8,
            child: FilledButton.icon(
              key: const ValueKey('amaze-library-pad-use-color'),
              icon: const PhosphorIcon(PhosphorIconsLight.check, size: 16),
              label: Text(loc.amazePadUseColor),
              onPressed: () {
                final color = _sandbox.pending!;
                widget.onPickColor?.call(SRGBColor(color.toARGB32()));
                setState(() => _sandbox.pending = null);
              },
            ),
          ),
        if (touched)
          Positioned(
            right: 4,
            top: 4,
            child: IconButton(
              key: const ValueKey('amaze-library-pad-clear'),
              tooltip: loc.amazePadClear,
              iconSize: 18,
              visualDensity: VisualDensity.compact,
              color: widget.ink,
              icon: const PhosphorIcon(PhosphorIconsLight.eraser),
              onPressed: clear,
            ),
          ),
      ],
    );
  }
}

/// An item in a tool sandbox: a polyline, optionally closed and filled.
class _Item {
  _Item(this.points, {this.closed = false, this.text});

  List<Offset> points;
  bool closed;
  Color? fill;
  String? text;

  Rect get bounds {
    var rect = Rect.fromPoints(points.first, points.first);
    for (final p in points) {
      rect = rect.expandToInclude(Rect.fromPoints(p, p));
    }
    return rect;
  }

  Path get path {
    final path = Path()..addPolygon(points, closed);
    return path;
  }
}

/// The state and behavior of a tool sandbox, in strip coordinates.
class _Sandbox {
  _Sandbox(this.kind, this.tool, this.ink) {
    reset();
  }

  final PadKind kind;
  final Tool? tool;
  final Color ink;

  final items = <_Item>[];
  bool touched = false;

  // Gesture state.
  Offset? start, current;
  List<Offset> path = [];
  final selected = <_Item>{};
  bool _moving = false, _transforming = false;
  Map<_Item, List<Offset>> _origin = {};
  Offset? _center;
  Color? pending;
  Color? magnifier;
  double rotation = 0, scale = 1;
  final trail = <(Offset, int)>[];

  static const swatches = [
    Color(0xFFE53935),
    Color(0xFFFB8C00),
    Color(0xFFFDD835),
    Color(0xFF43A047),
    Color(0xFF1E88E5),
    Color(0xFF8E24AA),
    Color(0xFF262626),
  ];

  bool get trailAlive => trail.isNotEmpty;

  void reset() {
    items.clear();
    selected.clear();
    path = [];
    start = current = null;
    pending = magnifier = null;
    rotation = 0;
    scale = 1;
    trail.clear();
    touched = false;
    if (kind == PadKind.select ||
        kind == PadKind.slice ||
        kind == PadKind.nudge ||
        kind == PadKind.eraser ||
        kind == PadKind.rotate ||
        kind == PadKind.zoom) {
      // Three short lines and a small shape.
      for (var i = 0; i < 3; i++) {
        final y = 40.0 + i * 28;
        items.add(
          _Item([
            for (var j = 0; j <= 20; j++)
              Offset(60 + j * 9.0, y + sin(j / 3 + i) * 6),
          ]),
        );
      }
      items.add(
        _Item([
          const Offset(290, 45),
          const Offset(340, 45),
          const Offset(340, 95),
          const Offset(290, 95),
        ], closed: true),
      );
    }
  }

  Rect get _selectionBounds {
    Rect? rect;
    for (final item in selected) {
      rect = rect == null ? item.bounds : rect.expandToInclude(item.bounds);
    }
    return rect ?? Rect.zero;
  }

  Offset get _handle => _selectionBounds.bottomRight + const Offset(8, 8);

  void down(Offset p, Size size) {
    touched = true;
    start = current = p;
    path = [p];
    switch (kind) {
      case PadKind.select:
        if (selected.isNotEmpty && (p - _handle).distance < 16) {
          _transforming = true;
        } else if (selected.isNotEmpty &&
            _selectionBounds.inflate(6).contains(p)) {
          _moving = true;
        } else {
          selected.clear();
        }
        _origin = {for (final i in selected) i: List.of(i.points)};
        _center = _selectionBounds.center;
      case PadKind.eyedropper:
        magnifier = _swatchAt(p, size);
      case PadKind.text:
        final scaleFactor = tool is LabelTool ? (tool as LabelTool).scale : 2;
        items.add(
          _Item([p], text: 'Linewild')
            ..fill = tool is LabelTool
                ? (tool as LabelTool).foreground.toColor()
                : ink
            ..closed = scaleFactor > 0,
        );
      case PadKind.polygon:
        final points = items.isEmpty || items.last.closed
            ? null
            : items.last.points;
        if (points == null) {
          items.add(_Item([p]));
        } else if (points.length > 2 && (p - points.first).distance < 14) {
          items.last.closed = true;
        } else {
          points.add(p);
        }
      case PadKind.laser:
        trail.add((p, DateTime.now().millisecondsSinceEpoch));
      default:
    }
    _apply(p, p);
  }

  void move(Offset p, Size size) {
    final previous = current ?? p;
    current = p;
    path.add(p);
    switch (kind) {
      case PadKind.eyedropper:
        magnifier = _swatchAt(p, size);
      case PadKind.laser:
        trail.add((p, DateTime.now().millisecondsSinceEpoch));
      case PadKind.rotate:
        rotation += (p.dx - previous.dx) / 80;
      case PadKind.zoom:
        scale = (scale * pow(1.01, previous.dy - p.dy)).clamp(0.3, 4.0);
      default:
    }
    _apply(previous, p);
  }

  void up(Offset p, Size size) {
    final s = start;
    switch (kind) {
      case PadKind.select:
        if (!_moving && !_transforming && path.length > 2) {
          final lasso = Path()..addPolygon(path, true);
          selected
            ..clear()
            ..addAll(items.where((i) => i.points.every(lasso.contains)));
        }
        _moving = _transforming = false;
      case PadKind.slice:
        if (s != null) _slice(s, p);
      case PadKind.shapes || PadKind.straightedge:
        if (s != null && (p - s).distance > 4) items.add(_shape(s, p));
      case PadKind.pattern:
        if (s != null) {
          items.add(
            _Item([s, Offset(p.dx, s.dy), p, Offset(s.dx, p.dy)], closed: true)
              ..fill = ink.withValues(alpha: 0.2),
          );
        }
      case PadKind.eyedropper:
        pending = _swatchAt(p, size) ?? pending;
        magnifier = null;
      default:
    }
    path = [];
    start = current = null;
  }

  void _apply(Offset from, Offset to) {
    switch (kind) {
      case PadKind.select when _moving:
        final delta = to - (start ?? to);
        for (final entry in _origin.entries) {
          entry.key.points = [for (final o in entry.value) o + delta];
        }
      case PadKind.select when _transforming:
        final center = _center!;
        final a0 = (start! - center).direction;
        final a1 = (to - center).direction;
        final s = (to - center).distance / max((start! - center).distance, 1);
        for (final entry in _origin.entries) {
          entry.key.points = [
            for (final o in entry.value)
              () {
                final v = o - center;
                final angle = v.direction + a1 - a0;
                return center + Offset.fromDirection(angle, v.distance * s);
              }(),
          ];
        }
      case PadKind.nudge:
        const radius = 22.0;
        final delta = to - from;
        for (final item in items) {
          item.points = [
            for (final p in item.points)
              () {
                final d = (p - to).distance;
                return d < radius ? p + delta * (1 - d / radius) : p;
              }(),
          ];
        }
      case PadKind.eraser:
        _erase(to);
      default:
    }
  }

  void _erase(Offset at) {
    const radius = 10.0;
    final whole =
        tool is EraserTool && (tool as EraserTool).mode == EraserMode.path;
    final result = <_Item>[];
    for (final item in items) {
      final hit = item.points.any((p) => (p - at).distance < radius);
      if (!hit) {
        result.add(item);
        continue;
      }
      if (whole) continue;
      // Stroke mode: cut away the touched points.
      var piece = <Offset>[];
      for (final p in item.points) {
        if ((p - at).distance < radius) {
          if (piece.length > 1) result.add(_Item(piece));
          piece = [];
        } else {
          piece.add(p);
        }
      }
      if (piece.length > 1) result.add(_Item(piece));
    }
    items
      ..clear()
      ..addAll(result);
  }

  void _slice(Offset a, Offset b) {
    final result = <_Item>[];
    final normal = Offset(-(b - a).dy, (b - a).dx);
    final unit = normal / max(normal.distance, 1);
    for (final item in items) {
      final pts = item.points;
      int? cut;
      for (var i = 0; i < pts.length - 1 && cut == null; i++) {
        if (_intersects(a, b, pts[i], pts[i + 1])) cut = i;
      }
      if (cut == null || item.closed) {
        result.add(item);
        continue;
      }
      // The pieces separate slightly.
      result
        ..add(_Item([for (final p in pts.sublist(0, cut + 1)) p + unit * 3]))
        ..add(_Item([for (final p in pts.sublist(cut + 1)) p - unit * 3]));
    }
    items
      ..clear()
      ..addAll(result);
  }

  static bool _intersects(Offset p1, Offset p2, Offset q1, Offset q2) {
    double cross(Offset a, Offset b) => a.dx * b.dy - a.dy * b.dx;
    final r = p2 - p1, s = q2 - q1;
    final denom = cross(r, s);
    if (denom == 0) return false;
    final t = cross(q1 - p1, s) / denom;
    final u = cross(q1 - p1, r) / denom;
    return t >= 0 && t <= 1 && u >= 0 && u <= 1;
  }

  /// Snaps [end] to 15° steps for lines and to a square for boxes.
  Offset snapped(Offset s, Offset end) {
    if (kind == PadKind.straightedge || _shapeKind == 'line') {
      final v = end - s;
      final step = pi / 12;
      final angle = (v.direction / step).round() * step;
      if ((angle - v.direction).abs() < pi / 45) {
        return s + Offset.fromDirection(angle, v.distance);
      }
      return end;
    }
    final w = (end.dx - s.dx).abs(), h = (end.dy - s.dy).abs();
    if ((w - h).abs() < max(w, h) * .08) {
      final side = max(w, h);
      return s +
          Offset(side * (end.dx - s.dx).sign, side * (end.dy - s.dy).sign);
    }
    return end;
  }

  String get _shapeKind {
    final tool = this.tool;
    if (tool is! ShapeTool) return 'line';
    return switch (tool.property.shape) {
      LineShape() => 'line',
      CircleShape() => 'circle',
      TriangleShape() => 'triangle',
      _ => 'rectangle',
    };
  }

  _Item _shape(Offset s, Offset raw) {
    final e = snapped(s, raw);
    if (kind == PadKind.straightedge || _shapeKind == 'line') {
      return _Item([s, e]);
    }
    final rect = Rect.fromPoints(s, e);
    return switch (_shapeKind) {
      'circle' => _Item([
        for (var i = 0; i < 36; i++)
          rect.center +
              Offset(
                cos(i / 36 * 2 * pi) * rect.width / 2,
                sin(i / 36 * 2 * pi) * rect.height / 2,
              ),
      ], closed: true),
      'triangle' => _Item([
        rect.bottomLeft,
        rect.topCenter,
        rect.bottomRight,
      ], closed: true),
      _ => _Item([
        rect.topLeft,
        rect.topRight,
        rect.bottomRight,
        rect.bottomLeft,
      ], closed: true),
    };
  }

  Rect _swatchRect(int i, Size size) {
    final w = (size.width - 32) / swatches.length;
    return Rect.fromLTWH(16 + i * w + 3, size.height * .3, w - 6, 40);
  }

  Color? _swatchAt(Offset p, Size size) {
    for (var i = 0; i < swatches.length; i++) {
      if (_swatchRect(i, size).contains(p)) return swatches[i];
    }
    return null;
  }

  String sizeLabel(Offset s, Offset e) {
    final v = e - s;
    if (kind == PadKind.straightedge || _shapeKind == 'line') {
      final degrees = (v.direction * 180 / pi).round();
      return '${v.distance.round()} px · $degrees°';
    }
    return '${v.dx.abs().round()} × ${v.dy.abs().round()}';
  }
}

class _SandboxPainter extends CustomPainter {
  _SandboxPainter(this.sandbox, this.loc, {super.repaint});

  final _Sandbox sandbox;
  final AppLocalizations loc;

  @override
  void paint(Canvas canvas, Size size) {
    final s = sandbox;
    final ink = Paint()
      ..color = s.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const accent = LwColors.greenDeep;
    final guide = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.save();
    if (s.kind == PadKind.rotate || s.kind == PadKind.zoom) {
      final c = size.center(Offset.zero);
      canvas
        ..translate(c.dx, c.dy)
        ..rotate(s.rotation)
        ..scale(s.scale)
        ..translate(-c.dx, -c.dy);
      canvas.drawRect(
        Rect.fromCenter(center: c, width: size.width * .8, height: 120),
        guide,
      );
    }
    for (final item in s.items) {
      if (item.text != null) {
        final painter = TextPainter(
          text: TextSpan(
            text: loc.amazePadSampleWord,
            style: TextStyle(
              color: item.fill ?? s.ink,
              fontSize: 22,
              fontWeight: FontWeight.w500,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        painter.paint(canvas, item.points.first - Offset(0, 14));
        continue;
      }
      if (item.points.length < 2) {
        canvas.drawCircle(item.points.first, 2.5, ink);
        continue;
      }
      if (item.fill != null) {
        canvas.drawPath(item.path, Paint()..color = item.fill!);
        if (s.kind == PadKind.pattern) _hatch(canvas, item.bounds);
      }
      canvas.drawPath(
        item.path,
        s.selected.contains(item) ? (Paint.from(ink)..color = accent) : ink,
      );
    }
    canvas.restore();
    // Live gesture feedback.
    final start = s.start, current = s.current;
    switch (s.kind) {
      case PadKind.select:
        if (s.path.length > 1 && !s._moving && !s._transforming) {
          _dashed(canvas, Path()..addPolygon(s.path, false), guide);
        }
        if (s.selected.isNotEmpty) {
          canvas.drawRect(s._selectionBounds.inflate(6), guide);
          canvas.drawCircle(s._handle, 7, Paint()..color = accent);
        }
      case PadKind.slice when start != null && current != null:
        _dashed(canvas, Path()..addPolygon([start, current], false), guide);
      case PadKind.nudge || PadKind.eraser when current != null:
        canvas.drawCircle(current, s.kind == PadKind.nudge ? 22 : 10, guide);
      case PadKind.shapes || PadKind.straightedge
          when start != null && current != null:
        final preview = s._shape(start, current);
        canvas.drawPath(preview.path, ink);
        _bubble(canvas, current, s.sizeLabel(start, s.snapped(start, current)));
      case PadKind.pattern when start != null && current != null:
        final rect = Rect.fromPoints(start, current);
        canvas.drawRect(rect, guide);
        _hatch(canvas, rect);
      case PadKind.eyedropper:
        for (var i = 0; i < _Sandbox.swatches.length; i++) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              s._swatchRect(i, size),
              const Radius.circular(6),
            ),
            Paint()..color = _Sandbox.swatches[i],
          );
        }
        final magnifier = s.magnifier;
        if (magnifier != null && current != null) {
          final at = current - const Offset(0, 46);
          canvas
            ..drawCircle(at, 22, Paint()..color = magnifier)
            ..drawCircle(at, 22, Paint.from(guide)..strokeWidth = 3);
        }
        final pending = s.pending;
        if (pending != null) {
          canvas.drawCircle(
            Offset(24, size.height - 22),
            12,
            Paint()..color = pending,
          );
        }
      case PadKind.laser:
        final now = DateTime.now().millisecondsSinceEpoch;
        s.trail.removeWhere((e) => now - e.$2 > 1000);
        for (var i = 1; i < s.trail.length; i++) {
          final age = (now - s.trail[i].$2) / 1000;
          canvas.drawLine(
            s.trail[i - 1].$1,
            s.trail[i].$1,
            Paint()
              ..color = const Color(0xFFE53935).withValues(alpha: 1 - age)
              ..strokeWidth = 5
              ..strokeCap = StrokeCap.round,
          );
        }
      case PadKind.polygon when s.items.isNotEmpty && !s.items.last.closed:
        for (final p in s.items.last.points) {
          canvas.drawCircle(p, 3, Paint()..color = accent);
        }
      default:
    }
  }

  void _hatch(Canvas canvas, Rect rect) {
    canvas.save();
    canvas.clipRect(rect);
    final paint = Paint()
      ..color = sandbox.ink.withValues(alpha: 0.5)
      ..strokeWidth = 1.2;
    for (var x = rect.left - rect.height; x < rect.right; x += 8) {
      canvas.drawLine(
        Offset(x, rect.bottom),
        Offset(x + rect.height, rect.top),
        paint,
      );
    }
    canvas.restore();
  }

  void _dashed(Canvas canvas, Path path, Paint paint) {
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 9) {
        canvas.drawPath(
          metric.extractPath(d, min(d + 5, metric.length)),
          paint,
        );
      }
    }
  }

  void _bubble(Canvas canvas, Offset at, String text) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 11),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final rect = Rect.fromLTWH(
      at.dx + 10,
      at.dy - 28,
      painter.width + 12,
      painter.height + 6,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(999)),
      Paint()..color = const Color(0xE6262626),
    );
    painter.paint(canvas, rect.topLeft + const Offset(6, 3));
  }

  @override
  bool shouldRepaint(_SandboxPainter oldDelegate) => true;
}
