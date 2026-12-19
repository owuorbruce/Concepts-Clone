import 'dart:convert';
import 'dart:math' show Point;

import 'package:butterfly/src/generated/i18n/app_localizations.dart';
import 'package:butterfly/views/amaze/objects/object_favorites.dart';
import 'package:butterfly/views/amaze/objects/object_library.dart';
import 'package:butterfly/views/amaze/objects/object_placement.dart';
import 'package:butterfly/views/amaze/objects/object_store.dart';
import 'package:butterfly/views/amaze/search_text.dart';
import 'package:butterfly_api/butterfly_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/mocks.dart';

const _svg =
    '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10">'
    '<rect width="10" height="10"/></svg>';

ButterflyComponent _shape() => ButterflyComponent(
  elements: [
    PadElement.shape(
      firstPosition: const Point(-50.0, -25.0),
      secondPosition: const Point(50.0, 25.0),
    ),
  ],
);

/// An SVG object that can't become strokes: it is rotated.
ButterflyComponent _rotatedSvg() => ButterflyComponent(
  elements: [
    SvgElement(
      source: 'data:image/svg+xml;base64,${base64Encode(utf8.encode(_svg))}',
      width: 10,
      height: 10,
      rotation: 0.5,
    ),
  ],
);

ButterflyComponent _door() => ButterflyComponent(
  elements: [
    PadElement.shape(
      firstPosition: const Point(-18.0, -2.0),
      secondPosition: const Point(18.0, 2.0),
      extra: {
        kOpeningExtraKey: {'kind': 'door', 'widthIn': 36},
      },
    ),
  ],
);

ObjectPack _pack(
  String id,
  List<String> keys, {
  Map<String, ButterflyComponent> components = const {},
}) => ObjectPack(
  id: id,
  name: id,
  editable: true,
  source: .user,
  objects: [
    for (final key in keys)
      ObjectEntry.fromComponent(
        id,
        id,
        NamedItem(name: key, item: components[key] ?? _shape()),
      ),
  ],
);

Finder _tile(String packId, String key) =>
    find.byKey(ValueKey(('amaze-object', packId, key)));
Finder _packHeader(String id) =>
    find.byKey(ValueKey(('amaze-object-pack', id)));
Finder _star(String packId, String key) =>
    find.byKey(ValueKey(('amaze-object-star', packId, key)));
final _search = find.byKey(const ValueKey('amaze-objects-search'));
final _clear = find.byKey(const ValueKey('lw-text-field-clear'));

String _tooltipOf(WidgetTester tester, Finder tile) => tester
    .widget<Tooltip>(
      find.descendant(of: tile, matching: find.byType(Tooltip)).first,
    )
    .message!;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pumpPanel(
    WidgetTester tester, {
    List<ObjectPack> packs = const [],
    Future<ObjectPackLoad> Function()? report,
    bool editable = true,
    double height = 1600,
  }) async {
    tester.view.physicalSize = Size(1280, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: kObjectLibraryWidth,
              child: ObjectLibraryPanel(
                editable: editable,
                onClose: () {},
                onPlace: (_) {},
                loadPackReport:
                    report ?? () async => (packs: packs, failed: <String>[]),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('F04 search text', () {
    test('punctuation and repeated spaces are ignored', () {
      expect(normalizeSearch('  Living —  Sofa-bed! '), 'living sofa bed');
      expect(
        searchMatches('Living — Sofa', normalizeSearch('living--sofa')),
        isTrue,
      );
      expect(searchMatches(null, 'x'), isFalse);
      expect(searchMatches(null, ''), isTrue);
    });
  });

  testWidgets('F01 the X clears the search and shows everything again', (
    tester,
  ) async {
    await pumpPanel(
      tester,
      packs: [
        _pack('A', ['Sofa', 'Chair']),
      ],
    );
    expect(_clear, findsNothing);
    await tester.enterText(_search, 'sofa');
    await tester.pumpAndSettle();
    expect(_tile('A', 'Chair'), findsNothing);
    await tester.tap(_clear);
    await tester.pumpAndSettle();
    expect(_clear, findsNothing);
    expect(_tile('A', 'Chair'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.descendant(of: _search, matching: find.byType(TextField)),
          )
          .controller!
          .text,
      isEmpty,
    );
  });

  testWidgets('F02 while searching, a pack shows matches of all', (
    tester,
  ) async {
    await pumpPanel(
      tester,
      packs: [
        _pack('A', ['Sofa', 'Chair', 'Sink']),
      ],
    );
    Text count() => tester.widget<Text>(
      find.byKey(const ValueKey(('amaze-object-pack-count', 'A'))),
    );
    expect(count().data, '3');
    await tester.enterText(_search, 's');
    await tester.pumpAndSettle();
    expect(count().data, '2 of 3');
  });

  testWidgets('F03 collapsing during a search keeps the saved state', (
    tester,
  ) async {
    await pumpPanel(
      tester,
      packs: [
        _pack('A', ['Sofa']),
      ],
    );
    await tester.enterText(_search, 'sofa');
    await tester.pumpAndSettle();
    await tester.tap(_packHeader('A'));
    await tester.pumpAndSettle();
    expect(_tile('A', 'Sofa'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(kObjectCollapsedKey), isNull);

    // Clearing the search shows the saved (open) state again.
    await tester.enterText(_search, '');
    await tester.pumpAndSettle();
    expect(_tile('A', 'Sofa'), findsOneWidget);
    // A new search opens every pack again.
    await tester.enterText(_search, 'sofa');
    await tester.pumpAndSettle();
    expect(_tile('A', 'Sofa'), findsOneWidget);
  });

  testWidgets('F04 extra spaces and punctuation still find the object', (
    tester,
  ) async {
    await pumpPanel(
      tester,
      packs: [
        _pack('A', ['Living — Sofa bed', 'Chair']),
      ],
    );
    await tester.enterText(_search, '  sofa--bed ');
    await tester.pumpAndSettle();
    expect(_tile('A', 'Living — Sofa bed'), findsOneWidget);
    expect(_tile('A', 'Chair'), findsNothing);
  });

  testWidgets('F05 a tile tooltip shows the full name', (tester) async {
    const name = 'Extra long sectional sofa with chaise';
    await pumpPanel(
      tester,
      packs: [
        _pack('A', [name]),
      ],
    );
    expect(_tooltipOf(tester, _tile('A', name)), name);
  });

  group('F06 pack failures', () {
    test('the loader names the packs that failed', () async {
      final report = await loadObjectPacksReporting(
        MockButterflyFileSystem(),
        bundled: ['packs/missing.bfly'],
      );
      expect(report.failed, ['missing']);
    });

    testWidgets('the panel warns about packs that failed', (tester) async {
      await pumpPanel(
        tester,
        report: () async => (
          packs: [
            _pack('A', ['Sofa']),
          ],
          failed: ['Garden', ''],
        ),
      );
      final warning = find.byKey(const ValueKey('amaze-objects-packs-failed'));
      expect(warning, findsOneWidget);
      expect(
        find.descendant(
          of: warning,
          matching: find.text('2 packs could not be loaded: Garden, Packs'),
        ),
        findsOneWidget,
      );
      expect(_tile('A', 'Sofa'), findsOneWidget);
    });

    testWidgets('the warning shows even when no pack loaded', (tester) async {
      await pumpPanel(
        tester,
        report: () async => (packs: <ObjectPack>[], failed: ['Garden']),
      );
      expect(find.text('1 pack could not be loaded: Garden'), findsOneWidget);
      expect(find.text('No objects yet'), findsOneWidget);
    });
  });

  testWidgets('F07 a failed load offers to try again', (tester) async {
    var calls = 0;
    await pumpPanel(
      tester,
      report: () async {
        calls++;
        if (calls == 1) throw StateError('broken');
        return (
          packs: [
            _pack('A', ['Sofa']),
          ],
          failed: <String>[],
        );
      },
    );
    expect(find.byKey(const ValueKey('amaze-objects-load-failed')), findsOne);
    await tester.tap(find.byKey(const ValueKey('amaze-objects-retry')));
    await tester.pumpAndSettle();
    expect(_tile('A', 'Sofa'), findsOneWidget);
    expect(calls, 2);
  });

  testWidgets('F08 two quick stars both stay', (tester) async {
    await pumpPanel(
      tester,
      packs: [
        _pack('A', ['Sofa', 'Chair']),
      ],
    );
    // Both taps happen before either change is stored.
    await tester.tap(_star('A', 'Sofa'));
    await tester.tap(_star('A', 'Chair'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(kObjectFavoritesKey), ['A|Sofa', 'A|Chair']);
  });

  group('F10 objects that stay pictures', () {
    test('a rotated SVG stays a picture; shapes do not', () {
      expect(objectStaysPicture(_rotatedSvg()), isTrue);
      expect(objectStaysPicture(_shape()), isFalse);
    });

    testWidgets('they show a badge and say why', (tester) async {
      await pumpPanel(
        tester,
        packs: [
          _pack('A', ['Photo', 'Sofa'], components: {'Photo': _rotatedSvg()}),
        ],
      );
      Finder badge(String key) => find.descendant(
        of: _tile('A', key),
        matching: find.byKey(const ValueKey('amaze-object-picture-badge')),
      );
      expect(badge('Photo'), findsOneWidget);
      expect(badge('Sofa'), findsNothing);
      expect(
        _tooltipOf(tester, _tile('A', 'Photo')),
        "Photo\nPlaced as a picture: it can't be erased in parts",
      );
    });
  });

  testWidgets('F11 a new search starts at the top', (tester) async {
    await pumpPanel(
      tester,
      height: 600,
      packs: [
        _pack('A', [for (var i = 0; i < 60; i++) 'Chair $i']),
      ],
    );
    final scroll = find.descendant(
      of: find.byKey(const ValueKey('amaze-objects-scroll')),
      matching: find.byType(Scrollable),
    );
    await tester.drag(scroll.first, const Offset(0, -800));
    await tester.pumpAndSettle();
    ScrollPosition position() =>
        tester.state<ScrollableState>(scroll.first).position;
    expect(position().pixels, greaterThan(0));
    await tester.enterText(_search, 'chair 1');
    await tester.pumpAndSettle();
    expect(position().pixels, 0);
  });

  group('F12 placement guidance', () {
    testWidgets('explains tap and drag when the drawing can be edited', (
      tester,
    ) async {
      await pumpPanel(
        tester,
        packs: [
          _pack('A', ['Sofa', 'Door'], components: {'Door': _door()}),
        ],
      );
      expect(find.byKey(const ValueKey('amaze-objects-hint')), findsOneWidget);
      expect(_tooltipOf(tester, _tile('A', 'Door')), 'Door\nGoes into a wall');
      expect(_tooltipOf(tester, _tile('A', 'Sofa')), 'Sofa');
      // Not while searching.
      await tester.enterText(_search, 'sofa');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('amaze-objects-hint')), findsNothing);
    });

    testWidgets('no hint when the drawing can\'t be edited', (tester) async {
      await pumpPanel(
        tester,
        editable: false,
        packs: [
          _pack('A', ['Sofa']),
        ],
      );
      expect(find.byKey(const ValueKey('amaze-objects-hint')), findsNothing);
    });
  });
}
