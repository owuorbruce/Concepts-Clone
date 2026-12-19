import 'dart:math' as math;

import 'package:butterfly/bloc/document_bloc.dart';
import 'package:butterfly/helpers/element.dart';
import 'package:butterfly/renderers/renderer.dart';
import 'package:butterfly_api/butterfly_api.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'object_placement.dart';

/// Kinds of artwork that can't be saved as an object yet.
enum UnsupportedObjectKind { text, markdown, pdf, table, texture }

/// Why a selection can't be saved as an object.
enum ObjectSelectionProblem {
  /// Nothing with a size is selected.
  empty,

  /// The selection has text, PDF pages, tables or textures.
  unsupported,

  /// An image or SVG the selection uses is missing from the drawing, or
  /// lives outside it, so the object would be broken elsewhere.
  missingAsset,
}

/// A selection checked for saving: the elements with their images and SVGs
/// packaged into them, or why it can't be saved.
@immutable
class ObjectSelection {
  const ObjectSelection._({
    this.elements = const [],
    this.rect = Rect.zero,
    this.problem,
    this.unsupported = const {},
    this.packagedAssets = 0,
  });

  /// The elements, in drawing order, each with every asset it uses as a
  /// data URI, so they don't depend on the drawing they came from.
  final List<PadElement> elements;

  /// The bounds of [elements] in the drawing.
  final Rect rect;
  final ObjectSelectionProblem? problem;

  /// The kinds that made the selection [ObjectSelectionProblem.unsupported].
  final Set<UnsupportedObjectKind> unsupported;

  /// How many images or SVGs were copied out of the drawing.
  final int packagedAssets;

  bool get canSave => problem == null;
}

UnsupportedObjectKind? _unsupportedKind(PadElement element) =>
    switch (element) {
      TextElement() => .text,
      MarkdownElement() => .markdown,
      PdfElement() => .pdf,
      TableElement() => .table,
      TextureElement() => .texture,
      PenElement() ||
      ShapeElement() ||
      PolygonElement() ||
      SvgElement() ||
      ImageElement() => null,
    };

/// The MIME type of image [data] from its first bytes, PNG when unknown.
String imageMimeType(Uint8List data) {
  bool starts(List<int> magic) =>
      data.length >= magic.length &&
      Iterable.generate(magic.length).every((i) => data[i] == magic[i]);
  if (starts(const [0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  if (starts(const [0x47, 0x49, 0x46, 0x38])) return 'image/gif';
  if (data.length >= 12 &&
      starts(const [0x52, 0x49, 0x46, 0x46]) &&
      String.fromCharCodes(data.sublist(8, 12)) == 'WEBP') {
    return 'image/webp';
  }
  return 'image/png';
}

/// Thrown inside [prepareObjectSelection] when an asset can't be packaged.
class _MissingAsset implements Exception {
  const _MissingAsset();
}

/// [source] as a data URI holding the asset's bytes. Data URIs stay as
/// they are; anything else must be an asset of [document].
String _packageSource(NoteData document, String source, {required bool svg}) {
  final uri = Uri.tryParse(source);
  if (uri == null) throw const _MissingAsset();
  if (uri.isScheme('data')) {
    if (uri.data == null) throw const _MissingAsset();
    return source;
  }
  // Web and other links would make the object depend on a server.
  if (uri.hasScheme && !uri.isScheme('file')) throw const _MissingAsset();
  final data = getDataFromSource(document, source);
  if (data == null || data.isEmpty) throw const _MissingAsset();
  return UriData.fromBytes(
    data,
    mimeType: svg ? 'image/svg+xml' : imageMimeType(data),
  ).toString();
}

ElementPaint _packagePaint(NoteData document, ElementPaint paint) =>
    switch (paint) {
      ImageElementPaint() => paint.copyWith(
        source: _packageSource(document, paint.source, svg: false),
      ),
      SvgElementPaint() => paint.copyWith(
        source: _packageSource(document, paint.source, svg: true),
      ),
      SolidElementPaint() || GradientElementPaint() => paint,
    };

PathShape _packageShape(NoteData document, PathShape shape) => switch (shape) {
  CircleShape() => shape.copyWith(
    fillPaint: _packagePaint(document, shape.fillPaint),
  ),
  RectangleShape() => shape.copyWith(
    fillPaint: _packagePaint(document, shape.fillPaint),
  ),
  TriangleShape() => shape.copyWith(
    fillPaint: _packagePaint(document, shape.fillPaint),
  ),
  LineShape() => shape,
};

PadElement _packageElement(NoteData document, PadElement element) =>
    switch (element) {
      ImageElement() => element.copyWith(
        source: _packageSource(document, element.source, svg: false),
      ),
      SvgElement() => element.copyWith(
        source: _packageSource(document, element.source, svg: true),
      ),
      PenElement(:final property) => element.copyWith(
        property: property.copyWith(
          paint: _packagePaint(document, property.paint),
          fillPaint: _packagePaint(document, property.fillPaint),
        ),
      ),
      PolygonElement(:final property) => element.copyWith(
        property: property.copyWith(
          paint: _packagePaint(document, property.paint),
          fillPaint: _packagePaint(document, property.fillPaint),
        ),
      ),
      ShapeElement(:final property) => element.copyWith(
        property: property.copyWith(
          paint: _packagePaint(document, property.paint),
          shape: _packageShape(document, property.shape),
        ),
      ),
      _ => element,
    };

int _assetCount(PadElement element) =>
    element.sources.where((s) => !s.startsWith('data:')).length;

/// The bounds of [elements], or null when none has a size.
Rect? objectSelectionBounds(Iterable<PadElement> elements) {
  Rect? bounds;
  for (final element in elements) {
    final rect = Renderer.fromInstance(element).rect;
    if (rect == null || !rect.isFinite) continue;
    bounds = bounds?.expandToInclude(rect) ?? rect;
  }
  return bounds;
}

/// Checks [elements] (in drawing order) for saving as an object and copies
/// the images and SVGs they use from [document] into them.
///
/// The elements in the drawing are not changed.
ObjectSelection prepareObjectSelection(
  NoteData document,
  Iterable<PadElement> elements,
) {
  final list = elements.toList();
  if (list.isEmpty) return const ObjectSelection._(problem: .empty);
  final unsupported = {...list.map(_unsupportedKind).nonNulls};
  if (unsupported.isNotEmpty) {
    return ObjectSelection._(problem: .unsupported, unsupported: unsupported);
  }
  final packaged = <PadElement>[];
  var assets = 0;
  try {
    for (final element in list) {
      assets += _assetCount(element);
      packaged.add(_packageElement(document, element));
    }
  } on _MissingAsset {
    return const ObjectSelection._(problem: .missingAsset);
  }
  final rect = objectSelectionBounds(packaged);
  if (rect == null) return const ObjectSelection._(problem: .empty);
  return ObjectSelection._(
    elements: packaged,
    rect: rect,
    packagedAssets: assets,
  );
}

/// The object's elements centered on the origin at their drawn size, with
/// new ids. Connectors between selected elements keep pointing at each
/// other, as when the object is placed.
List<PadElement> centerObjectElements(ObjectSelection selection) =>
    transformComponentElements(
      selection.elements.map(Renderer.fromInstance),
      selection.rect,
      Rect.fromCenter(
        center: Offset.zero,
        width: selection.rect.width,
        height: selection.rect.height,
      ),
    );

/// The stored object for [selection] with the [thumbnail].
ButterflyComponent buildObjectComponent(
  ObjectSelection selection, {
  Uint8List? thumbnail,
}) => ButterflyComponent(
  elements: centerObjectElements(selection),
  thumbnail: thumbnail,
);

/// The smallest side of a rendered preview, in drawing units, so a straight
/// line still gets a visible picture.
const kObjectThumbnailMinSide = 8.0;

/// The area a preview of [rect] covers: at least
/// [kObjectThumbnailMinSide] on each side, with a small margin.
Rect objectThumbnailArea(Rect rect) {
  final side = math.max(rect.width, rect.height);
  final margin = math.max(side * 0.02, 1.0);
  return Rect.fromCenter(
    center: rect.center,
    width: math.max(rect.width, kObjectThumbnailMinSide) + margin * 2,
    height: math.max(rect.height, kObjectThumbnailMinSide) + margin * 2,
  );
}

/// A transparent PNG of only [renderers] (the selected artwork, already
/// set up in the editor) over [rect], at most [kThumbnailWidth] pixels on
/// its long side. Other artwork overlapping it is left out.
///
/// Returns null if the picture can't be made; the object then shows its
/// artwork without a stored preview.
Future<Uint8List?> renderObjectThumbnail(
  DocumentBloc bloc,
  List<Renderer<PadElement>> renderers,
  Rect rect,
) async {
  final state = bloc.state;
  if (state is! DocumentLoadSuccess || renderers.isEmpty) return null;
  final area = objectThumbnailArea(rect);
  final quality = kThumbnailWidth / math.max(area.width, area.height);
  try {
    final rendererCubit = bloc.editorController.rendererCubit;
    final viewport = rendererCubit.state.cameraViewport.unbake(
      unbakedElements: renderers,
    );
    final data = await rendererCubit.render(
      bloc.editorController,
      state.data,
      state.page,
      state.info,
      ImageExportOptions(
        width: area.width,
        height: area.height,
        x: area.left,
        y: area.top,
        renderBackground: false,
        quality: quality,
      ),
      cameraViewport: viewport,
      docState: state,
    );
    return data?.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } catch (e) {
    debugPrint('Could not render the object preview: $e');
    return null;
  }
}
