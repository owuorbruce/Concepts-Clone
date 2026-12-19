import 'dart:convert';
import 'dart:math' show Point;

import 'package:butterfly/src/generated/i18n/app_localizations.dart';
import 'package:butterfly/views/amaze/objects/object_browse.dart';
import 'package:butterfly/views/amaze/objects/object_favorites.dart';
import 'package:butterfly/views/amaze/objects/object_history.dart';
import 'package:butterfly/views/amaze/objects/object_info.dart';
import 'package:butterfly/views/amaze/objects/object_library.dart';
import 'package:butterfly/views/amaze/objects/object_library_settings.dart';
import 'package:butterfly/views/amaze/objects/object_placement.dart';
import 'package:butterfly/views/amaze/objects/object_search.dart';
import 'package:butterfly/views/amaze/objects/object_store.dart';
import 'package:butterfly/views/amaze/search_text.dart';
import 'package:butterfly_api/butterfly_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

ButterflyComponent _shape([Map<String, dynamic> extra = const {}]) =>
    ButterflyComponent(
      elements: [
        PadElement.shape(
          firstPosition: const Point(-50.0, -25.0),
          secondPosition: const Point(50.0, 25.0),
          extra: extra,
        ),
      ],
    );

String _svgUri(String body) => Uri.dataFromString(
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 10">$body</svg>',
  mimeType: 'image/svg+xml',
  encoding: utf8,
).toString();

ButterflyComponent _svg({double rotation = 0}) => ButterflyComponent(
  elements: [
    PadElement.svg(
      source: _svgUri(
        '<rect x="0.5" y="0.5" width="19" height="9" fill="none" '
        'stroke="#374151"/>',
      ),
      position: const Point(-100.0, -50.0),
      width: 200,
      height: 100,
      rotation: rotation,
    ),
  ],
);

ButterflyComponent _furniture() => _shape({
  'furnishing': {
    'id': 'sofa',
    'widthIn': 84,
    'depthIn': 36,
    'heightIn': 30,
    'material': 'Fabric',
  },
});

ButterflyComponent _door() => _shape({
  kOpeningExtraKey: {'kind': 'door', 'widthIn': 36},
});

ButterflyComponent _window() => _shape({
  kOpeningExtraKey: {'kind': 'window', 'widthIn': 48},
});

ButterflyComponent _wall() => _shape({
  kWallExtraKey: {'thicknessIn': 6},
});

ObjectEntry _entry(
  String packId,
  String packName,
  String key, [
  ButterflyComponent? component,
]) => ObjectEntry.fromComponent(
  packId,
  packName,
  NamedItem(name: key, item: component ?? _shape()),
);

ObjectPack _pack(
  String id,
  List<String> keys, {
  String? name,
  ObjectPackSource source = .user,
  Map<String, ButterflyComponent> components = const {},
  String author = '',
  ObjectPackOrigin? origin,
}) {
  final packName = name ?? id;
  return ObjectPack(
    id: id,
    name: packName,
    editable: source == .user,
    source: source,
    author: author,
    origin: origin,
    objects: [
      for (final key in keys) _entry(id, packName, key, components[key]),
    ],
  );
}

Finder _tile(String packId, String key, [String prefix = 'amaze-object']) =>
    find.byKey(ValueKey((prefix, packId, key)));
Finder _star(String packId, String key) =>
    find.byKey(ValueKey(('amaze-object-star', packId, key)));
Finder _info(String packId, String key) =>
    find.byKey(ValueKey(('amaze-object-info', packId, key)));
Finder _packHeader(String id) =>
    find.byKey(ValueKey(('amaze-object-pack', id)));
Finder _category(String packId, String category) =>
    find.byKey(ValueKey(('amaze-object-category', packId, category)));
Finder _key(String key) => find.byKey(ValueKey(key));
final _search = _key('amaze-objects-search');

/// The names of the visible tiles of [packId], top to bottom, left to
/// right.
List<String> _tileOrder(WidgetTester tester, String packId) {
  final tiles = find
      .byWidgetPredicate((widget) {
        final key = widget.key;
        return key is ValueKey<(String, String, String)> &&
            key.value.$1 == 'amaze-object' &&
            key.value.$2 == packId;
      })
      .evaluate()
      .toList();
  tiles.sort((a, b) {
    final pa = tester.getTopLeft(find.byWidget(a.widget));
    final pb = tester.getTopLeft(find.byWidget(b.widget));
    final byY = pa.dy.compareTo(pb.dy);
    return byY != 0 ? byY : pa.dx.compareTo(pb.dx);
  });
  return [
    for (final e in tiles)
      (e.widget.key! as ValueKey<(String, String, String)>).value.$3,
  ];
}

ObjectBrowseResult _browse(
  List<ObjectPack> packs, {
  String query = '',
  String? category,
  ObjectPackFilter pack = ObjectPackFilter.all,
  bool favoritesOnly = false,
  ObjectSort sort = ObjectSort.authored,
  ObjectFavorites favorites = const ObjectFavorites(),
  ObjectHistory history = const ObjectHistory(),
}) => browseObjects(
  packs,
  filter: ObjectBrowseFilter(
    query: normalizeSearch(query),
    category: category,
    pack: pack,
    favoritesOnly: favoritesOnly,
  ),
  sort: sort,
  favorites: favorites,
  history: history,
);

List<String> _names(ObjectBrowseResult result) => [
  for (final pack in result.packs)
    for (final group in pack.groups)
      for (final entry in group.entries) entry.key,
];

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ObjectHistory.resetForTest();
    ObjectFavorites.debugWrite = null;
  });

  Future<void> pumpPanel(
    WidgetTester tester,
    List<ObjectPack> packs, {
    bool editable = true,
    Size size = const Size(1280, 1600),
    double width = kObjectLibraryWidth,
  }) async {
    tester.view.physicalSize = size;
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
              width: width,
              child: ObjectLibraryPanel(
                editable: editable,
                onClose: () {},
                onPlace: (_) {},
                loadPackReport: () async => (packs: packs, failed: <String>[]),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openOptions(WidgetTester tester) async {
    await tester.tap(_key('amaze-objects-options'));
    await tester.pumpAndSettle();
  }

  Future<void> chooseFromMenu(
    WidgetTester tester,
    Finder anchor,
    Finder item,
  ) async {
    await tester.tap(anchor);
    await tester.pumpAndSettle();
    await tester.tap(item);
    await tester.pumpAndSettle();
  }

  Future<void> confirm(WidgetTester tester) async {
    expect(_key('amaze-objects-confirm'), findsOneWidget);
    await tester.tap(_key('amaze-objects-confirm-ok'));
    await tester.pumpAndSettle();
  }

  group('C01 aliases', () {
    final cases = [
      ('couch', 'Living — Sofa'),
      ('settee', 'Living — Sofa'),
      ('tv', 'Living — TV Stand'),
      ('television', 'Living — Large Screen TV 75"'),
      ('fridge', 'Kitchen — Refrigerator'),
      ('automobile', 'Garage — Car'),
      ('vehicle', 'Garage — Car'),
      ('closet', "Office / Storage — Wardrobe 4'"),
      ('restroom', 'Bathroom — Toilet'),
      ('washroom', 'Bathroom — Toilet'),
      ('cooker', 'Kitchen — Range / Stove'),
      ('bike', 'Garage — Bicycle'),
      ('armchair', 'Sunroom — Lounge Chair'),
      ('lounge chair', 'Living — Armchair'),
      ('bookcase', "Office / Storage — Bookshelf 3'"),
      ('ac', 'HVAC — Air Conditioner'),
      ('air conditioner', 'HVAC — AC Unit'),
      ('socket', 'Electrical — Electrical Outlet'),
      ('staircase', 'Framing — Stairs (flight)'),
      ('dinner table', "Dining — Dining Table 6'"),
    ];
    for (final (query, key) in cases) {
      test('"$query" finds $key', () {
        final entry = _entry('p', 'Pack', key);
        expect(objectSearchRank(entry, normalizeSearch(query)), isNotNull);
      });
    }

    test('aliases only attach to whole words', () {
      for (final name in ['Wall Rack', 'Stack', 'Accent Chair', 'Sofabed']) {
        final index = ObjectSearchIndex.build(
          _entry('p', 'Pack', name),
          aliasGroups: kObjectAliasGroups,
        );
        expect(index.aliasWords, isEmpty, reason: name);
      }
      expect(objectSearchRank(_entry('p', 'Pack', 'Wall Rack'), 'ac'), isNull);
      expect(objectSearchRank(_entry('p', 'Pack', 'Stack'), 'ac'), isNull);
      // Unrelated objects are not found by an alias.
      expect(objectSearchRank(_entry('p', 'Pack', 'Lamp'), 'couch'), isNull);
    });

    test('a new alias group needs no other change', () {
      final index = ObjectSearchIndex.build(
        _entry('p', 'Pack', 'Ottoman'),
        aliasGroups: const [
          ['ottoman', 'footstool'],
        ],
      );
      expect(index.rank('footstool'), 3);
    });
  });

  group('C02 multiword search', () {
    final packs = [
      _pack('f', [
        'Living — Sofa',
        'Bedroom — Queen Bed',
        'Bedroom — King Bed',
        'Kitchen — Base Cabinet 24"',
        'Kitchen — Refrigerator',
        'Garage — Car',
        'Garage — SUV',
        'HVAC — Car Charger',
      ], name: 'Furniture (to scale)'),
      _pack('a', ['Door 36"', 'Window 48"'], name: 'Architecture'),
    ];
    for (final (query, expected) in [
      ('living sofa', ['Living — Sofa']),
      ('bedroom queen', ['Bedroom — Queen Bed']),
      ('architecture door', ['Door 36"']),
      ('kitchen cabinet', ['Kitchen — Base Cabinet 24"']),
      ('garage car', ['Garage — Car']),
      ('Garage,  CAR!', ['Garage — Car']),
      ('garage couch', <String>[]),
    ]) {
      test('"$query"', () {
        expect(_names(_browse(packs, query: query)), expected);
      });
    }
  });

  group('C03 relevance', () {
    test('exact, prefix, name, alias, then category or pack', () {
      final pack = _pack('p', [
        'Lamp',
        'Settee',
        'Corner Sofa',
        'Sofa Bed',
        'Sofa',
      ], name: 'Sofa World');
      expect(_names(_browse([pack], query: 'sofa')), [
        'Sofa',
        'Sofa Bed',
        'Corner Sofa',
        'Settee',
        'Lamp',
      ]);
      // The same every time.
      expect(
        _names(_browse([pack], query: 'sofa')),
        _names(_browse([pack], query: 'sofa')),
      );
    });

    test('ties keep the authored order', () {
      final pack = _pack('p', ['Sofa B', 'Sofa A', 'Sofa C']);
      expect(_names(_browse([pack], query: 'sofa')), [
        'Sofa B',
        'Sofa A',
        'Sofa C',
      ]);
    });

    test('a chosen sort wins over relevance', () {
      final pack = _pack('p', ['Corner Sofa', 'Sofa', 'Beige Sofa']);
      expect(
        _names(_browse([pack], query: 'sofa', sort: ObjectSort.nameAscending)),
        ['Beige Sofa', 'Corner Sofa', 'Sofa'],
      );
    });

    test('the pack with the best match comes first while searching', () {
      final packs = [
        _pack('a', ['Corner Sofa']),
        _pack('b', ['Sofa']),
      ];
      expect(_browse(packs, query: 'sofa').packs.map((p) => p.pack.id), [
        'b',
        'a',
      ]);
      expect(_browse(packs).packs.map((p) => p.pack.id), ['a', 'b']);
    });
  });

  group('B04 sorting', () {
    final pack = _pack('p', ['Chair', 'bench', 'Armoire', 'Desk']);
    test('authored, A–Z and Z–A', () {
      expect(_names(_browse([pack])), ['Chair', 'bench', 'Armoire', 'Desk']);
      expect(_names(_browse([pack], sort: ObjectSort.nameAscending)), [
        'Armoire',
        'bench',
        'Chair',
        'Desk',
      ]);
      expect(_names(_browse([pack], sort: ObjectSort.nameDescending)), [
        'Desk',
        'Chair',
        'bench',
        'Armoire',
      ]);
    });

    test('most and recently used, ties in authored order', () {
      final history = const ObjectHistory()
          .placed('p|Desk', DateTime(2026, 1, 1))
          .placed('p|Desk', DateTime(2026, 1, 2))
          .placed('p|Armoire', DateTime(2026, 1, 3));
      expect(
        _names(_browse([pack], sort: ObjectSort.mostUsed, history: history)),
        ['Desk', 'Armoire', 'Chair', 'bench'],
      );
      expect(
        _names(
          _browse([pack], sort: ObjectSort.recentlyUsed, history: history),
        ),
        ['Armoire', 'Desk', 'Chair', 'bench'],
      );
    });
  });

  group('B01–B06 filters and counts', () {
    final packs = [
      _pack('u', ['Living — Sofa', 'Kitchen — Sink', 'Lamp'], name: 'Mine'),
      _pack(
        'b',
        ['Living — Chair', 'Kitchen — Oven', 'Kitchen — Sink'],
        name: 'Bundled',
        source: .bundled,
      ),
    ];

    test('categories come from the loaded objects', () {
      final result = _browse(packs);
      expect(result.categories, ['Living', 'Kitchen']);
      expect(result.hasUncategorized, isTrue);
      expect(result.total, 6);
    });

    test('category, pack, favorites and search combine', () {
      const favorites = ObjectFavorites(
        favorites: ['u|Kitchen — Sink', 'b|Kitchen — Sink', 'b|Living — Chair'],
      );
      final result = _browse(
        packs,
        query: 'sink',
        category: 'Kitchen',
        pack: ObjectPackFilter.bundled,
        favoritesOnly: true,
        favorites: favorites,
      );
      expect(result.packs.map((p) => p.pack.id), ['b']);
      expect(_names(result), ['Kitchen — Sink']);
      expect(result.total, 1);
      expect(_names(_browse(packs, category: kUncategorizedFilter)), ['Lamp']);
      expect(
        _browse(
          packs,
          pack: ObjectPackFilter.installed,
        ).packs.map((p) => p.pack.id),
        ['u'],
      );
      // Objects without a category come first, as in the panel.
      expect(_names(_browse(packs, pack: const ObjectPackFilter.pack('u'))), [
        'Lamp',
        'Living — Sofa',
        'Kitchen — Sink',
      ]);
    });

    test('counts are per pack and category, each object once', () {
      final result = _browse(packs, query: 'kitchen');
      final bundled = result.packs.firstWhere((p) => p.pack.id == 'b');
      expect(bundled.matched, 2);
      final kitchen = bundled.groups.single;
      expect(kitchen.category, 'Kitchen');
      expect(kitchen.entries, hasLength(2));
      expect(kitchen.total, 2);
      expect(result.total, 3);
    });

    testWidgets('the total does not count favorites twice', (tester) async {
      SharedPreferences.setMockInitialValues({
        kObjectFavoritesKey: ['u|Lamp'],
      });
      await pumpPanel(tester, packs);
      expect(_key('amaze-objects-favorites'), findsOneWidget);
      expect(
        tester.widget<Text>(_key('amaze-objects-total')).data,
        '6 objects',
      );
    });

    testWidgets('B01 the category filter lists every category', (tester) async {
      await pumpPanel(tester, packs);
      await tester.tap(_key('amaze-objects-category-filter'));
      await tester.pumpAndSettle();
      for (final option in ['*', 'Living', 'Kitchen', kUncategorizedFilter]) {
        expect(
          find.byKey(ValueKey(('amaze-objects-category-option', option))),
          findsOneWidget,
          reason: option,
        );
      }
      await tester.tap(
        find.byKey(
          const ValueKey(('amaze-objects-category-option', 'Kitchen')),
        ),
      );
      await tester.pumpAndSettle();
      expect(_tile('u', 'Kitchen — Sink'), findsOneWidget);
      expect(_tile('b', 'Kitchen — Oven'), findsOneWidget);
      expect(_tile('u', 'Living — Sofa'), findsNothing);
      expect(_tile('u', 'Lamp'), findsNothing);
      expect(
        tester.widget<Text>(_key('amaze-objects-total')).data,
        '3 objects',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey(('amaze-object-pack-count', 'b'))),
            )
            .data,
        '2 of 3',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(
                const ValueKey(('amaze-object-category-count', 'b', 'Kitchen')),
              ),
            )
            .data,
        '2 of 2',
      );
    });

    testWidgets('B03 the pack filter lists every pack and kind', (
      tester,
    ) async {
      await pumpPanel(tester, packs);
      await tester.tap(_key('amaze-objects-pack-filter'));
      await tester.pumpAndSettle();
      for (final option in ['*', 'bundled', 'installed', 'pack:u', 'pack:b']) {
        expect(
          find.byKey(ValueKey(('amaze-objects-pack-option', option))),
          findsOneWidget,
          reason: option,
        );
      }
      await tester.tap(
        find.byKey(const ValueKey(('amaze-objects-pack-option', 'installed'))),
      );
      await tester.pumpAndSettle();
      expect(_packHeader('u'), findsOneWidget);
      expect(_packHeader('b'), findsNothing);
    });

    testWidgets('B02 favorites only, with search and an empty state', (
      tester,
    ) async {
      await pumpPanel(tester, packs);
      await tester.tap(_key('amaze-objects-favorites-only'));
      await tester.pumpAndSettle();
      expect(
        find.text('No favorites yet. Tap the star on an object to add it.'),
        findsOneWidget,
      );

      await tester.tap(_key('amaze-objects-favorites-only'));
      await tester.pumpAndSettle();
      await tester.tap(_star('u', 'Kitchen — Sink'));
      await tester.pumpAndSettle();
      await tester.tap(_star('b', 'Living — Chair'));
      await tester.pumpAndSettle();
      await tester.tap(_key('amaze-objects-favorites-only'));
      await tester.pumpAndSettle();
      // No separate Favorites section: each favorite shows once.
      expect(_key('amaze-objects-favorites'), findsNothing);
      expect(_tile('u', 'Kitchen — Sink'), findsOneWidget);
      expect(_tile('b', 'Living — Chair'), findsOneWidget);
      expect(_tile('b', 'Kitchen — Sink'), findsNothing);
      expect(
        tester.widget<Text>(_key('amaze-objects-total')).data,
        '2 objects',
      );

      await tester.enterText(_search, 'chair');
      await tester.pumpAndSettle();
      expect(_tile('u', 'Kitchen — Sink'), findsNothing);
      expect(_tile('b', 'Living — Chair'), findsOneWidget);
    });

    testWidgets('C04 one reset clears the search and filters, not the sort', (
      tester,
    ) async {
      await pumpPanel(tester, packs);
      await chooseFromMenu(
        tester,
        _key('amaze-objects-sort'),
        _key('amaze-objects-sort-nameDescending'),
      );
      await chooseFromMenu(
        tester,
        _key('amaze-objects-category-filter'),
        find.byKey(
          const ValueKey(('amaze-objects-category-option', 'Kitchen')),
        ),
      );
      await tester.enterText(_search, 'zzz');
      await tester.pumpAndSettle();
      expect(_key('amaze-objects-no-results'), findsOneWidget);
      expect(
        find.text('Try another word, or reset the filters.'),
        findsOneWidget,
      );

      await tester.tap(_key('amaze-objects-empty-reset'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: _search, matching: find.byType(EditableText)),
            )
            .controller
            .text,
        isEmpty,
      );
      expect(_tile('u', 'Lamp'), findsOneWidget);
      expect(_key('amaze-objects-reset-filters'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(kObjectSortKey), 'nameDescending');
      expect(_tileOrder(tester, 'u'), [
        'Lamp',
        'Living — Sofa',
        'Kitchen — Sink',
      ]);
    });
  });

  group('B05 collapsing', () {
    final packs = [
      _pack('a', ['Living — Sofa', 'Kitchen — Sink']),
      _pack('b', ['Lamp'], name: 'All'),
    ];

    testWidgets('a category stays collapsed after a rebuild', (tester) async {
      await pumpPanel(tester, packs);
      await tester.tap(_category('a', 'Living'));
      await tester.pumpAndSettle();
      expect(_tile('a', 'Living — Sofa'), findsNothing);
      expect(_tile('a', 'Kitchen — Sink'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(kObjectCollapsedCategoriesKey), ['a|Living']);

      await tester.pumpWidget(const SizedBox());
      await pumpPanel(tester, packs);
      expect(_tile('a', 'Living — Sofa'), findsNothing);
    });

    testWidgets('a search opens everything and never saves its changes', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        kObjectCollapsedKey: ['b'],
        kObjectCollapsedCategoriesKey: ['a|Living'],
      });
      await pumpPanel(tester, packs);
      expect(_tile('b', 'Lamp'), findsNothing);
      expect(_tile('a', 'Living — Sofa'), findsNothing);

      await tester.enterText(_search, 'a');
      await tester.pumpAndSettle();
      expect(_tile('b', 'Lamp'), findsOneWidget);
      expect(_tile('a', 'Living — Sofa'), findsOneWidget);
      await tester.tap(_category('a', 'Kitchen'));
      await tester.pumpAndSettle();
      expect(_tile('a', 'Kitchen — Sink'), findsNothing);

      await tester.enterText(_search, '');
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(kObjectCollapsedCategoriesKey), ['a|Living']);
      expect(prefs.getStringList(kObjectCollapsedKey), ['b']);
      expect(_tile('a', 'Kitchen — Sink'), findsOneWidget);
      expect(_tile('a', 'Living — Sofa'), findsNothing);
    });

    testWidgets('collapse all and expand all', (tester) async {
      await pumpPanel(tester, packs);
      await openOptions(tester);
      await tester.tap(_key('amaze-objects-collapse-all'));
      await tester.pumpAndSettle();
      expect(_tile('a', 'Kitchen — Sink'), findsNothing);
      expect(_tile('b', 'Lamp'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(kObjectCollapsedKey), ['a', 'b']);

      await openOptions(tester);
      await tester.tap(_key('amaze-objects-expand-all'));
      await tester.pumpAndSettle();
      expect(_tile('a', 'Kitchen — Sink'), findsOneWidget);
      expect(_tile('b', 'Lamp'), findsOneWidget);
      expect(prefs.getStringList(kObjectCollapsedKey), isEmpty);
    });
  });

  group('B07 density', () {
    testWidgets('the tile size is kept', (tester) async {
      final packs = [
        _pack('a', ['Sofa']),
      ];
      await pumpPanel(tester, packs);
      expect(tester.getSize(_tile('a', 'Sofa')).height, 112);
      await openOptions(tester);
      await tester.tap(_key('amaze-objects-density'));
      await tester.pumpAndSettle();
      await tester.tap(_key('amaze-objects-density-large'));
      await tester.pumpAndSettle();
      expect(tester.getSize(_tile('a', 'Sofa')).height, 148);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(kObjectDensityKey), 'large');

      await tester.pumpWidget(const SizedBox());
      await pumpPanel(tester, packs);
      expect(tester.getSize(_tile('a', 'Sofa')).height, 148);
    });

    testWidgets('compact tiles keep their buttons usable', (tester) async {
      SharedPreferences.setMockInitialValues({kObjectDensityKey: 'compact'});
      await pumpPanel(tester, [
        _pack('a', ['Sofa', 'Chair']),
      ]);
      final size = tester.getSize(_tile('a', 'Sofa'));
      expect(size.width, greaterThanOrEqualTo(72));
      expect(size.height, 96);
      for (final button in [_star('a', 'Sofa'), _info('a', 'Sofa')]) {
        final side = tester.getSize(button);
        expect(side.width, side.height);
        expect(side.width, greaterThanOrEqualTo(36));
        expect(side.width, lessThanOrEqualTo(size.width / 2));
      }
      // The info and star buttons don't overlap.
      expect(
        tester.getTopRight(_info('a', 'Sofa')).dx,
        lessThanOrEqualTo(tester.getTopLeft(_star('a', 'Sofa')).dx),
      );
    });
  });

  group('G04 tile buttons', () {
    testWidgets('large tiles give each button the full touch target', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({kObjectDensityKey: 'large'});
      await pumpPanel(tester, [
        _pack('a', ['Sofa', 'Chair']),
      ]);
      final tile = tester.getRect(_tile('a', 'Sofa'));
      final star = tester.getRect(_star('a', 'Sofa'));
      final info = tester.getRect(_info('a', 'Sofa'));
      expect(star.size, const Size(44, 44));
      expect(info.size, const Size(44, 44));
      expect(info.overlaps(star), isFalse);
      // The middle of the tile, where a drag starts, is free.
      expect(star.contains(tile.center), isFalse);
      expect(info.contains(tile.center), isFalse);
    });
  });

  group('B08 hidden packs', () {
    testWidgets('hiding keeps favorites and can be undone', (tester) async {
      SharedPreferences.setMockInitialValues({
        kObjectFavoritesKey: ['a|Sofa'],
      });
      final packs = [
        _pack('a', ['Sofa']),
        _pack('b', ['Lamp']),
      ];
      await pumpPanel(tester, packs);
      await chooseFromMenu(
        tester,
        find.byKey(const ValueKey(('amaze-object-pack-menu', 'a'))),
        find.byKey(const ValueKey(('amaze-object-pack-hide', 'a'))),
      );
      expect(_packHeader('a'), findsNothing);
      // Hidden packs are left out of quick access too.
      expect(_key('amaze-objects-favorites'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(kObjectHiddenPacksKey), ['a']);
      expect(prefs.getStringList(kObjectFavoritesKey), ['a|Sofa']);

      await chooseFromMenu(
        tester,
        find.byKey(const ValueKey(('amaze-object-pack-menu', 'b'))),
        find.byKey(const ValueKey(('amaze-object-pack-hide', 'b'))),
      );
      // Never a dead end: the way back is right there.
      expect(_key('amaze-objects-all-hidden'), findsOneWidget);
      await tester.tap(_key('amaze-objects-show-hidden'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey(('amaze-objects-show-pack', 'a'))),
      );
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(_packHeader('a'), findsOneWidget);
      expect(_favoriteTile('a', 'Sofa'), findsOneWidget);
      expect(prefs.getStringList(kObjectHiddenPacksKey), ['b']);
    });
  });

  group('D recent and usage', () {
    test('D01 recent keeps 12 unique objects, newest first', () {
      var history = const ObjectHistory();
      for (var i = 0; i < 14; i++) {
        history = history.placed('p|$i', DateTime(2026, 1, 1, 0, i));
      }
      history = history.placed('p|5', DateTime(2026, 1, 2));
      expect(history.recent, hasLength(kObjectRecentLimit));
      expect(history.recent.first, 'p|5');
      expect(history.recent.where((e) => e == 'p|5'), hasLength(1));
      expect(history.recent, isNot(contains('p|0')));
      expect(history.usageOf('p|5'), 2);
    });

    test('D02 placements are counted and stored', () async {
      await ObjectHistory.recordPlacement('p|Sofa');
      await ObjectHistory.recordPlacement('p|Sofa');
      await ObjectHistory.recordPlacement('p|Lamp');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(kObjectRecentKey), ['p|Lamp', 'p|Sofa']);
      expect(jsonDecode(prefs.getString(kObjectUsageKey)!), {
        'p|Sofa': 2,
        'p|Lamp': 1,
      });
      ObjectHistory.resetForTest();
      final loaded = await ObjectHistory.load();
      expect(loaded.usageOf('p|Sofa'), 2);
      expect(loaded.frequent(), ['p|Sofa', 'p|Lamp']);
    });

    test('D03 clearing recent keeps counts and the other way round', () async {
      await ObjectHistory.recordPlacement('p|Sofa');
      final cleared = await ObjectHistory.clearRecent();
      expect(cleared.recent, isEmpty);
      expect(cleared.usageOf('p|Sofa'), 1);
      await ObjectHistory.recordPlacement('p|Lamp');
      final reset = await ObjectHistory.resetUsage();
      expect(reset.usage, isEmpty);
      expect(reset.recent, ['p|Lamp']);
    });

    test('D04 broken stored history is ignored, not fatal', () async {
      SharedPreferences.setMockInitialValues({
        kObjectRecentKey: ['p|A', 'p|A', 'gone|B'],
        kObjectUsageKey: 'not json',
        kObjectLastUsedKey: '{"p|A": "yesterday", "p|B": 5}',
      });
      final history = await ObjectHistory.load();
      expect(history.recent, ['p|A', 'gone|B']);
      expect(history.usage, isEmpty);
      expect(history.lastUsed, {'p|B': 5});
      final entries = {'p|A': _entry('p', 'P', 'A')};
      expect(ObjectHistory.resolve(history.recent, entries).map((e) => e.key), [
        'A',
      ]);
    });

    testWidgets('Recent and Frequently used sections', (tester) async {
      SharedPreferences.setMockInitialValues({
        kObjectRecentKey: ['a|Lamp', 'missing|X', 'a|Sofa'],
        kObjectUsageKey: '{"a|Sofa": 3, "a|Lamp": 1}',
      });
      await pumpPanel(tester, [
        _pack('a', ['Sofa', 'Lamp', 'Chair']),
      ]);
      expect(_key('amaze-objects-recent'), findsOneWidget);
      expect(_tile('a', 'Lamp', 'amaze-object-recent'), findsOneWidget);
      expect(_tile('a', 'Sofa', 'amaze-object-recent'), findsOneWidget);
      expect(
        tester.getTopLeft(_tile('a', 'Lamp', 'amaze-object-recent')).dx,
        lessThan(
          tester.getTopLeft(_tile('a', 'Sofa', 'amaze-object-recent')).dx,
        ),
      );
      // Off by default.
      expect(_key('amaze-objects-frequent'), findsNothing);

      await openOptions(tester);
      await tester.tap(_key('amaze-objects-show-frequent').first);
      await tester.pumpAndSettle();
      expect(_key('amaze-objects-frequent'), findsOneWidget);
      expect(_tile('a', 'Sofa', 'amaze-object-frequent'), findsOneWidget);

      await openOptions(tester);
      await tester.tap(_key('amaze-objects-show-recent').first);
      await tester.pumpAndSettle();
      expect(_key('amaze-objects-recent'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(kObjectShowRecentKey), isFalse);
      expect(prefs.getBool(kObjectShowFrequentKey), isTrue);

      // A new placement shows up at once.
      await tester.runAsync(() => ObjectHistory.recordPlacement('a|Chair'));
      await tester.pumpAndSettle();
      expect(_tile('a', 'Chair', 'amaze-object-frequent'), findsOneWidget);

      // Resetting the counts asks first.
      await openOptions(tester);
      await tester.tap(_key('amaze-objects-reset-usage'));
      await tester.pumpAndSettle();
      await tester.tap(_key('amaze-objects-confirm-cancel'));
      await tester.pumpAndSettle();
      expect(_key('amaze-objects-frequent'), findsOneWidget);
      await openOptions(tester);
      await tester.tap(_key('amaze-objects-reset-usage'));
      await tester.pumpAndSettle();
      await confirm(tester);
      await tester.runAsync(ObjectHistory.load);
      await tester.pumpAndSettle();
      expect(_key('amaze-objects-frequent'), findsNothing);
    });

    testWidgets('clear recent asks first', (tester) async {
      SharedPreferences.setMockInitialValues({
        kObjectRecentKey: ['a|Sofa'],
      });
      await pumpPanel(tester, [
        _pack('a', ['Sofa']),
      ]);
      expect(_key('amaze-objects-recent'), findsOneWidget);
      await openOptions(tester);
      await tester.tap(_key('amaze-objects-clear-recent'));
      await tester.pumpAndSettle();
      await confirm(tester);
      await tester.runAsync(ObjectHistory.load);
      await tester.pumpAndSettle();
      expect(_key('amaze-objects-recent'), findsNothing);
    });
  });

  group('A01 full names', () {
    testWidgets('read-only tiles name the object and say why', (tester) async {
      const name = 'Extra long sectional sofa with chaise';
      await pumpPanel(tester, [
        _pack('a', [name]),
      ], editable: false);
      final tooltip = tester.widget<Tooltip>(
        find
            .descendant(of: _tile('a', name), matching: find.byType(Tooltip))
            .first,
      );
      expect(tooltip.message, "$name\nThis drawing can't be edited");
    });

    testWidgets('screen readers get the full name', (tester) async {
      const name = 'Extra long sectional sofa with chaise and ottoman';
      final semantics = tester.ensureSemantics();
      await pumpPanel(tester, [
        _pack('a', [name, 'Door'], components: {'Door': _door()}),
      ]);
      expect(find.bySemanticsLabel(name), findsOneWidget);
      final door = tester.getSemantics(find.bySemanticsLabel('Door'));
      expect(door.label, 'Door');
      expect(door.hint, 'Goes into a wall');
      semantics.dispose();
    });

    testWidgets('touch users see the full name in the object info', (
      tester,
    ) async {
      const name = 'Extra long sectional sofa with chaise';
      await pumpPanel(tester, [
        _pack('a', [name]),
      ]);
      await tester.tap(_info('a', name));
      await tester.pumpAndSettle();
      expect(_key('amaze-object-info-dialog'), findsOneWidget);
      expect(
        find.descendant(
          of: _key('amaze-object-info-dialog'),
          matching: find.text(name),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a long press still starts a drag', (tester) async {
      await pumpPanel(tester, [
        _pack('a', ['Sofa']),
      ]);
      final gesture = await tester.startGesture(
        tester.getCenter(_tile('a', 'Sofa')),
      );
      await tester.pump(const Duration(milliseconds: 700));
      await gesture.moveBy(const Offset(-40, 0));
      await tester.pump();
      expect(
        find.byWidgetPredicate((w) => w is Opacity && w.opacity == 0.6),
        findsOneWidget,
      );
      await gesture.up();
      await tester.pumpAndSettle();
    });
  });

  group('A02 favorites', () {
    testWidgets('quick taps end in the intended state', (tester) async {
      await pumpPanel(tester, [
        _pack('a', ['Sofa', 'Lamp']),
      ]);
      for (var i = 0; i < 5; i++) {
        await tester.tap(_star('a', 'Sofa'));
        await tester.pump();
      }
      await tester.tap(
        find.byKey(const ValueKey(('amaze-object-pack-star', 'a'))),
      );
      await tester.tap(_star('a', 'Lamp'));
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(kObjectFavoritesKey), ['a|Sofa', 'a|Lamp']);
      expect(prefs.getStringList(kObjectFavoritePacksKey), ['a']);
    });

    testWidgets('a failed save is reported and does not block later ones', (
      tester,
    ) async {
      await pumpPanel(tester, [
        _pack('a', ['Sofa', 'Lamp']),
      ]);
      ObjectFavorites.debugWrite = (key, value) async => false;
      await tester.tap(_star('a', 'Sofa'));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't save the change. Try again."), findsOneWidget);
      expect(tester.widget<IconButton>(_star('a', 'Sofa')).isSelected, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(kObjectFavoritesKey) ?? [], isEmpty);

      ObjectFavorites.debugWrite = null;
      await tester.tap(_star('a', 'Lamp'));
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(_star('a', 'Lamp')).isSelected, isTrue);
      expect(prefs.getStringList(kObjectFavoritesKey), ['a|Lamp']);
    });

    testWidgets('a change that ends after the panel closed is safe', (
      tester,
    ) async {
      await pumpPanel(tester, [
        _pack('a', ['Sofa']),
      ]);
      await tester.tap(_star('a', 'Sofa'));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('A03 picture classification', () {
    test('only reads the component and remembers the answer', () {
      final picture = _svg(rotation: 0.5);
      final strokes = _svg();
      final before = picture.elements.single;
      expect(objectStaysPicture(picture), isTrue);
      expect(objectStaysPicture(strokes), isFalse);
      expect(objectStaysPicture(_wall()), isFalse);
      expect(objectStaysPicture(_shape()), isFalse);
      expect(identical(picture.elements.single, before), isTrue);
      expect(picture.elements.single.id, before.id);
      // A changed component is a new component with its own answer.
      final changed = picture.copyWith(elements: strokes.elements);
      expect(objectStaysPicture(changed), isFalse);
    });
  });

  group('E04 classification', () {
    test('from metadata, not names', () {
      expect(ObjectFacts.of(_furniture()).kind, ObjectKind.furniture);
      expect(ObjectFacts.of(_wall()).kind, ObjectKind.wall);
      expect(ObjectFacts.of(_door()).kind, ObjectKind.door);
      expect(ObjectFacts.of(_window()).kind, ObjectKind.window);
      expect(ObjectFacts.of(_svg()).kind, ObjectKind.artwork);
      expect(ObjectFacts.of(_svg(rotation: 0.5)).kind, ObjectKind.picture);
      expect(ObjectFacts.of(_shape()).kind, ObjectKind.component);
    });

    test('sizes only from metadata', () {
      final sofa = ObjectFacts.of(_furniture());
      expect((sofa.widthIn, sofa.depthIn, sofa.heightIn), (84.0, 36.0, 30.0));
      expect(sofa.material, 'Fabric');
      final door = ObjectFacts.of(_door());
      expect((door.widthIn, door.depthIn, door.heightIn), (36.0, null, null));
      expect(ObjectFacts.of(_wall()).thicknessIn, 6);
      final art = ObjectFacts.of(_svg());
      expect(
        (art.widthIn, art.depthIn, art.heightIn, art.material),
        (null, null, null, null),
      );
      final broken = ObjectFacts.of(
        _shape({
          'furnishing': {'widthIn': 'wide', 'depthIn': -2, 'material': ' '},
        }),
      );
      expect(
        (broken.widthIn, broken.depthIn, broken.material),
        (null, null, null),
      );
    });
  });

  group('E03 units', () {
    late AppLocalizations loc;
    setUpAll(() async {
      loc = await AppLocalizations.delegate.load(const Locale('en'));
    });

    test('every unit from the stored inches', () {
      String f(double inches, ObjectLengthUnit unit) =>
          formatObjectLength(inches, unit, loc);
      expect(f(30, .millimeters), '762 mm');
      expect(f(30, .centimeters), '76.2 cm');
      expect(f(30, .meters), '0.762 m');
      expect(f(30, .inches), '30 in');
      expect(f(30, .feetInches), '2 ft 6 in');
      expect(f(84, .feetInches), '7 ft 0 in');
      expect(f(11.96, .feetInches), '1 ft 0 in');
      expect(f(6.25, .feetInches), '6.3 in');
      expect(f(1, .millimeters), '25 mm');
      expect(f(12, .millimeters), '305 mm');
      expect(f(1000, .meters), '25.4 m');
    });

    test('showing a size again never drifts', () {
      const inches = 35.4;
      final first = formatObjectLength(inches, .centimeters, loc);
      for (var i = 0; i < 10; i++) {
        expect(formatObjectLength(inches, .centimeters, loc), first);
      }
      expect(first, '89.9 cm');
    });
  });

  group('E01 object info', () {
    Finder fact(String key) => find.byKey(ValueKey(('amaze-object-info', key)));

    testWidgets('shows what the metadata says, in the chosen unit', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({kObjectUnitKey: 'inches'});
      await pumpPanel(tester, [
        _pack(
          'f',
          ['Living — Sofa'],
          name: 'Furniture',
          components: {'Living — Sofa': _furniture()},
        ),
      ]);
      await tester.tap(_info('f', 'Living — Sofa'));
      await tester.pumpAndSettle();
      expect(_key('amaze-object-info-dialog'), findsOneWidget);
      String value(String key) => tester
          .widget<SelectableText>(
            find.descendant(
              of: fact(key),
              matching: find.byType(SelectableText),
            ),
          )
          .data!;
      expect(value('type'), 'Furniture');
      expect(value('category'), 'Living');
      expect(value('pack'), 'Furniture');
      expect(value('width'), '84 in');
      expect(value('depth'), '36 in');
      expect(value('height'), '30 in');
      expect(value('material'), 'Fabric');
      expect(value('editing'), 'Placed as elements you can select and change');
      expect(value('favorite'), 'Not in favorites');
      expect(fact('placement'), findsNothing);
      expect(fact('thickness'), findsNothing);

      await tester.tap(_key('amaze-object-info-favorite'));
      await tester.pumpAndSettle();
      expect(value('favorite'), 'In favorites');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(kObjectFavoritesKey), ['f|Living — Sofa']);
    });

    testWidgets('missing metadata is left out', (tester) async {
      await pumpPanel(tester, [
        _pack('a', ['Doodle'], components: {'Doodle': _svg()}),
      ]);
      await tester.tap(_info('a', 'Doodle'));
      await tester.pumpAndSettle();
      for (final key in [
        'category',
        'width',
        'depth',
        'height',
        'material',
        'placement',
      ]) {
        expect(fact(key), findsNothing, reason: key);
      }
      expect(fact('type'), findsOneWidget);
      expect(fact('editing'), findsOneWidget);
    });

    testWidgets('read-only drawings say so; doors need a wall', (tester) async {
      await pumpPanel(tester, [
        _pack('a', ['Door'], components: {'Door': _door()}),
      ], editable: false);
      await tester.tap(_info('a', 'Door'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: fact('editing'),
          matching: find.text("This drawing can't be edited"),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: fact('placement'),
          matching: find.text('Tap a wall to place it'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('small screens get a bottom sheet', (tester) async {
      await pumpPanel(
        tester,
        [
          _pack('a', ['Sofa']),
        ],
        size: const Size(400, 800),
        width: 400,
      );
      await tester.tap(_info('a', 'Sofa'));
      await tester.pumpAndSettle();
      expect(_key('amaze-object-info-sheet'), findsOneWidget);
      expect(_key('amaze-object-info-dialog'), findsNothing);
    });

    testWidgets('E02 the preview switches background and resets', (
      tester,
    ) async {
      await pumpPanel(tester, [
        _pack('a', ['Box'], components: {'Box': _svg()}),
      ]);
      await tester.tap(_info('a', 'Box'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey(('amaze-object-info-preview', false))),
        findsOneWidget,
      );
      await tester.tap(_key('amaze-object-info-background'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey(('amaze-object-info-preview', true))),
        findsOneWidget,
      );
      final viewer = tester.widget<InteractiveViewer>(
        find.byType(InteractiveViewer),
      );
      viewer.transformationController!.value = Matrix4.diagonal3Values(3, 3, 1);
      await tester.tap(_key('amaze-object-info-reset'));
      await tester.pump();
      expect(viewer.transformationController!.value, Matrix4.identity());
    });
  });

  group('E05 pack info', () {
    testWidgets('separate source fields give author and license', (
      tester,
    ) async {
      await pumpPanel(tester, [
        _pack(
          'a',
          ['Living — Sofa', 'Kitchen — Sink'],
          name: 'Furniture',
          source: .bundled,
          author: 'Someone · CC0-1.0',
          origin: const ObjectPackOrigin(
            author: 'Someone',
            license: 'CC0-1.0',
            url: 'https://example.com/pack',
          ),
        ),
      ]);
      await chooseFromMenu(
        tester,
        find.byKey(const ValueKey(('amaze-object-pack-menu', 'a'))),
        find.byKey(const ValueKey(('amaze-object-pack-info', 'a'))),
      );
      Finder row(String key) =>
          find.byKey(ValueKey(('amaze-object-pack-info', key)));
      expect(_key('amaze-object-pack-info'), findsOneWidget);
      expect(
        find.descendant(of: row('author'), matching: find.text('Someone')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row('license'), matching: find.text('CC0-1.0')),
        findsOneWidget,
      );
      expect(row('credits'), findsNothing);
      expect(
        find.descendant(of: row('objects'), matching: find.text('2')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row('categories'), matching: find.text('2')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row('kind'), matching: find.text('Bundled')),
        findsOneWidget,
      );
    });

    testWidgets('a combined author text is shown as written, no license', (
      tester,
    ) async {
      await pumpPanel(tester, [
        _pack('a', ['Sofa'], author: 'Someone · CC-BY-4.0'),
      ]);
      await chooseFromMenu(
        tester,
        find.byKey(const ValueKey(('amaze-object-pack-menu', 'a'))),
        find.byKey(const ValueKey(('amaze-object-pack-info', 'a'))),
      );
      Finder row(String key) =>
          find.byKey(ValueKey(('amaze-object-pack-info', key)));
      expect(
        find.descendant(
          of: row('credits'),
          matching: find.text('Someone · CC-BY-4.0'),
        ),
        findsOneWidget,
      );
      expect(row('license'), findsNothing);
      expect(row('author'), findsNothing);
      expect(row('version'), findsNothing);
      expect(row('description'), findsNothing);
      expect(
        find.descendant(of: row('kind'), matching: find.text('Installed')),
        findsOneWidget,
      );
    });

    test('the origin counts only when every object agrees', () {
      ButterflyComponent credited(String license) => _shape({
        'source': {'author': 'Someone', 'license': license},
      });
      expect(
        ObjectPackOrigin.of(credited('CC0-1.0')),
        const ObjectPackOrigin(author: 'Someone', license: 'CC0-1.0'),
      );
      expect(ObjectPackOrigin.of(_shape()), isNull);
    });
  });

  group('F preferences', () {
    test('broken values fall back to the defaults', () async {
      SharedPreferences.setMockInitialValues({
        kObjectDensityKey: 'huge',
        kObjectSortKey: 42,
        kObjectUnitKey: 'cubits',
        kObjectShowRecentKey: 'yes',
      });
      final settings = await ObjectLibrarySettings.load();
      expect(settings.density, ObjectDensity.standard);
      expect(settings.sort, ObjectSort.authored);
      expect(settings.unit, ObjectLengthUnit.centimeters);
      expect(settings.showRecent, isTrue);
      expect(settings.showFrequent, isFalse);
    });

    testWidgets('reset library preferences keeps favorites and history', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        kObjectDensityKey: 'large',
        kObjectSortKey: 'nameDescending',
        kObjectUnitKey: 'inches',
        kObjectHiddenPacksKey: ['b'],
        kObjectCollapsedKey: ['a'],
        kObjectCollapsedCategoriesKey: ['a|Living'],
        kObjectShowRecentKey: false,
        kObjectFavoritesKey: ['a|Sofa'],
        kObjectRecentKey: ['a|Sofa'],
        kObjectUsageKey: '{"a|Sofa": 2}',
      });
      await pumpPanel(tester, [
        _pack('a', ['Sofa']),
        _pack('b', ['Lamp']),
      ]);
      expect(_packHeader('b'), findsNothing);
      await openOptions(tester);
      await tester.tap(_key('amaze-objects-reset-preferences'));
      await tester.pumpAndSettle();
      await confirm(tester);
      final prefs = await SharedPreferences.getInstance();
      for (final key in kObjectLibraryPreferenceKeys) {
        expect(prefs.containsKey(key), isFalse, reason: key);
      }
      expect(prefs.getStringList(kObjectFavoritesKey), ['a|Sofa']);
      expect(prefs.getStringList(kObjectRecentKey), ['a|Sofa']);
      expect(prefs.getString(kObjectUsageKey), '{"a|Sofa": 2}');
      expect(_packHeader('b'), findsOneWidget);
      expect(_tile('a', 'Sofa'), findsOneWidget);
      expect(_key('amaze-objects-recent'), findsOneWidget);
    });

    testWidgets('the unit is kept and search text is not', (tester) async {
      final packs = [
        _pack('a', ['Sofa']),
      ];
      await pumpPanel(tester, packs);
      await openOptions(tester);
      await tester.tap(_key('amaze-objects-units'));
      await tester.pumpAndSettle();
      await tester.tap(_key('amaze-objects-unit-feetInches'));
      await tester.pumpAndSettle();
      await tester.enterText(_search, 'sofa');
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(kObjectUnitKey), 'feetInches');
      expect(prefs.getKeys().where((key) => key.contains('search')), isEmpty);
    });
  });
}

Finder _favoriteTile(String packId, String key) =>
    find.byKey(ValueKey(('amaze-object-favorite', packId, key)));
