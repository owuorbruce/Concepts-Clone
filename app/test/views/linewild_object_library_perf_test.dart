// Timings of the object library with synthetic catalogues. These are
// widget-test timings on the machine that runs the tests, not device
// measurements; they show how the work grows with the catalogue size and
// that the list builds only what is visible. The fixtures are made here and
// never shipped.
import 'dart:convert';
import 'dart:io' show ProcessInfo;
import 'dart:math' show Point;

import 'package:butterfly/src/generated/i18n/app_localizations.dart';
import 'package:butterfly/views/amaze/objects/object_browse.dart';
import 'package:butterfly/views/amaze/objects/object_history.dart';
import 'package:butterfly/views/amaze/objects/object_library.dart';
import 'package:butterfly/views/amaze/objects/object_library_settings.dart';
import 'package:butterfly/views/amaze/objects/object_store.dart';
import 'package:butterfly_api/butterfly_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _categories = [
  'Living',
  'Dining',
  'Kitchen',
  'Bedroom',
  'Bathroom',
  'Garage',
  'Office',
  'Garden',
];
const _words = ['Sofa', 'Table', 'Chair', 'Cabinet', 'Bed', 'Lamp', 'Shelf'];

ButterflyComponent _light() => ButterflyComponent(
  elements: [
    PadElement.shape(
      firstPosition: const Point(-50.0, -25.0),
      secondPosition: const Point(50.0, 25.0),
    ),
  ],
);

/// An SVG like the bundled furniture: many paths in one data URI.
ButterflyComponent _heavy(int seed) {
  final paths = [
    for (var i = 0; i < 40; i++)
      '<path d="M${i % 20} ${(i * 3 + seed) % 10} L${(i + 7) % 20} '
          '${(i * 5) % 10} Q10 5 ${(i + 3) % 20} ${(i * 7) % 10}" '
          'fill="none" stroke="#374151"/>',
  ].join();
  return ButterflyComponent(
    elements: [
      PadElement.svg(
        source: Uri.dataFromString(
          '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 10">'
          '$paths</svg>',
          mimeType: 'image/svg+xml',
          encoding: utf8,
        ).toString(),
        position: const Point(-100.0, -50.0),
        width: 200,
        height: 100,
      ),
    ],
  );
}

/// [count] objects over packs of up to 250, in eight categories.
List<ObjectPack> _catalogue(int count, {required bool heavy}) {
  final packs = <ObjectPack>[];
  for (var start = 0; start < count; start += 250) {
    final id = 'pack${packs.length}';
    final end = (start + 250).clamp(0, count);
    packs.add(
      ObjectPack(
        id: id,
        name: 'Pack ${packs.length}',
        editable: false,
        source: .user,
        objects: [
          for (var i = start; i < end; i++)
            ObjectEntry.fromComponent(
              id,
              'Pack ${packs.length}',
              NamedItem(
                name:
                    '${_categories[i % _categories.length]} — '
                    '${_words[i % _words.length]} $i',
                item: heavy ? _heavy(i) : _light(),
              ),
            ),
        ],
      ),
    );
  }
  return packs;
}

int _ms(Stopwatch watch) => watch.elapsedMilliseconds;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ObjectHistory.resetForTest();
  });

  test('browsing scales with the catalogue', () {
    for (final count in [122, 500, 1000, 2000]) {
      final packs = _catalogue(count, heavy: false);
      ObjectBrowseResult run(ObjectBrowseFilter filter, ObjectSort sort) =>
          browseObjects(packs, filter: filter, sort: sort);
      // The first run builds the search indexes.
      final first = Stopwatch()..start();
      run(const ObjectBrowseFilter(query: 'chair'), ObjectSort.authored);
      first.stop();
      final search = Stopwatch()..start();
      final found = run(
        const ObjectBrowseFilter(query: 'kitchen cabinet'),
        ObjectSort.authored,
      );
      search.stop();
      final sort = Stopwatch()..start();
      run(const ObjectBrowseFilter(), ObjectSort.nameDescending);
      sort.stop();
      final category = Stopwatch()..start();
      final kitchen = run(
        const ObjectBrowseFilter(category: 'Kitchen'),
        ObjectSort.authored,
      );
      category.stop();
      debugPrint(
        'perf browse n=$count: first search ${_ms(first)} ms, '
        'search ${_ms(search)} ms (${found.total} found), '
        'sort ${_ms(sort)} ms, category ${_ms(category)} ms '
        '(${kitchen.total})',
      );
      expect(
        kitchen.total,
        [for (var i = 0; i < count; i++) i].where((i) => i % 8 == 2).length,
      );
    }
  });

  for (final heavy in [false, true]) {
    final kind = heavy ? 'SVG-heavy' : 'lightweight';
    for (final count in [122, 500, 1000, 2000]) {
      testWidgets('$kind catalogue of $count objects', (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final packs = _catalogue(count, heavy: heavy);
        final rssBefore = ProcessInfo.currentRss;

        final open = Stopwatch()..start();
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
                    editable: true,
                    onClose: () {},
                    onPlace: (_) {},
                    loadPackReport: () async =>
                        (packs: packs, failed: <String>[]),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        open.stop();

        // Only what is on screen is built, whatever the catalogue size.
        int builtTiles() => find
            .byWidgetPredicate((widget) {
              final key = widget.key;
              return key is ValueKey<(String, String, String)> &&
                  key.value.$1 == 'amaze-object';
            })
            .evaluate()
            .length;
        expect(builtTiles(), lessThan(120));

        final search = Stopwatch()..start();
        await tester.enterText(
          find.byKey(const ValueKey('amaze-objects-search')),
          'kitchen cabinet',
        );
        await tester.pumpAndSettle();
        search.stop();
        await tester.enterText(
          find.byKey(const ValueKey('amaze-objects-search')),
          '',
        );
        await tester.pumpAndSettle();

        final sort = Stopwatch()..start();
        await tester.tap(find.byKey(const ValueKey('amaze-objects-sort')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('amaze-objects-sort-nameAscending')),
        );
        await tester.pumpAndSettle();
        sort.stop();
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString(kObjectSortKey), 'nameAscending');

        final category = Stopwatch()..start();
        await tester.tap(
          find.byKey(const ValueKey('amaze-objects-category-filter')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            const ValueKey(('amaze-objects-category-option', 'Kitchen')),
          ),
        );
        await tester.pumpAndSettle();
        category.stop();
        await tester.tap(
          find.byKey(const ValueKey('amaze-objects-reset-filters')),
        );
        await tester.pumpAndSettle();

        final favorites = Stopwatch()..start();
        final star = find.byWidgetPredicate((widget) {
          final key = widget.key;
          return key is ValueKey<(String, String, String)> &&
              key.value.$1 == 'amaze-object-star';
        }).first;
        for (var i = 0; i < 21; i++) {
          await tester.tap(star);
          await tester.pump();
        }
        await tester.pumpAndSettle();
        favorites.stop();
        expect(prefs.getStringList('amaze.objects.favorites'), hasLength(1));

        final scroll = Stopwatch()..start();
        final list = find.descendant(
          of: find.byKey(const ValueKey('amaze-objects-scroll')),
          matching: find.byType(Scrollable),
        );
        for (var i = 0; i < 10; i++) {
          await tester.drag(list.first, const Offset(0, -600));
          await tester.pump();
        }
        await tester.pumpAndSettle();
        scroll.stop();
        expect(builtTiles(), lessThan(120));

        tester.state<ScrollableState>(list.first).position.jumpTo(0);
        await tester.pumpAndSettle();
        final preview = Stopwatch()..start();
        await tester.tap(
          find.byWidgetPredicate((widget) {
            final key = widget.key;
            return key is ValueKey<(String, String, String)> &&
                key.value.$1 == 'amaze-object-info';
          }).first,
        );
        await tester.pumpAndSettle();
        preview.stop();
        expect(find.byType(InteractiveViewer), findsOneWidget);

        final rssAfter = ProcessInfo.currentRss;
        debugPrint(
          'perf panel $kind n=$count: open ${_ms(open)} ms, '
          'search ${_ms(search)} ms, sort ${_ms(sort)} ms, '
          'category ${_ms(category)} ms, 21 favorite taps '
          '${_ms(favorites)} ms, 10 scrolls ${_ms(scroll)} ms, '
          'info ${_ms(preview)} ms, RSS change '
          '${((rssAfter - rssBefore) / (1024 * 1024)).toStringAsFixed(1)} MB',
        );
      });
    }
  }
}
