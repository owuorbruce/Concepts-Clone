import 'dart:convert';
import 'dart:math' show Point;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:butterfly/api/file_system.dart';
import 'package:butterfly/models/defaults.dart';
import 'package:butterfly/src/generated/i18n/app_localizations.dart';
import 'package:butterfly/views/amaze/objects/object_favorites.dart';
import 'package:butterfly/views/amaze/objects/object_history.dart';
import 'package:butterfly/views/amaze/objects/object_library.dart';
import 'package:butterfly/views/amaze/objects/object_pack_actions.dart';
import 'package:butterfly/views/amaze/objects/object_pack_dialogs.dart';
import 'package:butterfly/views/amaze/objects/object_pack_manage.dart';
import 'package:butterfly/views/amaze/objects/object_pack_manager.dart';
import 'package:butterfly/views/amaze/objects/object_placement.dart';
import 'package:butterfly/views/amaze/objects/object_save.dart';
import 'package:butterfly/views/amaze/objects/object_store.dart';
import 'package:butterfly_api/butterfly_api.dart';
import 'package:butterfly_api/butterfly_text.dart' as text;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_leap/material_leap.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/mocks.dart';

PenElement _stroke(
  String id,
  List<Offset> points, {
  int color = 0xFFE53935,
  double width = 6,
  double rotation = 0,
}) => PadElement.pen(
  id: id,
  rotation: rotation,
  points: [for (final p in points) PathPoint(p.dx, p.dy)],
  property: PenProperty(
    strokeWidth: width,
    paint: ElementPaint.solid(color: SRGBColor(color)),
  ),
) as PenElement;

ShapeElement _rect(String id, Offset a, Offset b, {int color = 0xFF1E88E5}) =>
    PadElement.shape(
      id: id,
      firstPosition: Point(a.dx, a.dy),
      secondPosition: Point(b.dx, b.dy),
      property: ShapeProperty(
        shape: const RectangleShape(),
        strokeWidth: 3,
        paint: ElementPaint.solid(color: SRGBColor(color)),
      ),
    ) as ShapeElement;

/// A 1 × 1 PNG.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

/// The bounds of the points of every pen stroke in [elements].
Rect _points(Iterable<PadElement> elements) {
  Rect? rect;
  for (final element in elements.whereType<PenElement>()) {
    for (final p in element.points) {
      final point = Rect.fromLTWH(p.x, p.y, 0, 0);
      rect = rect?.expandToInclude(point) ?? point;
    }
  }
  return rect!;
}

Widget _app(Widget child, ButterflyFileSystem fileSystem) =>
    RepositoryProvider<ButterflyFileSystem>.value(
      value: fileSystem,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    );

/// Finds the widget keyed with [value], whatever the key's type argument.
Finder _key(Object value) => find.byWidgetPredicate(
  (widget) =>
      widget.key is ValueKey && (widget.key! as ValueKey).value == value,
);

/// The file system the current widget test uses; see [_pumpUntil].
ButterflyFileSystem? _currentFileSystem;

/// Pumps, letting real I/O (the bundled core pack) finish, until [done].
///
/// The mock pack storage only finishes listing files in real time, so each
/// round lists them once outside fake time, which lets listings started by
/// the widgets finish too.
Future<void> _pumpUntil(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 100; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync(() async {
      final system = _currentFileSystem?.buildDefaultPackSystem();
      if (system != null) {
        await system.initialize();
        await system.getFiles();
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
    });
    if (i >= 4 && done()) break;
  }
  await tester.pumpAndSettle();
}

bool _loaded() =>
    find.byType(CircularProgressIndicator).evaluate().isEmpty &&
    find.byType(LinearProgressIndicator).evaluate().isEmpty;

/// Settles after an action whose storage work finishes outside fake time.
Future<void> _settle(WidgetTester tester) => _pumpUntil(tester, _loaded);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ObjectHistory.resetForTest();
  });

  group('object names', () {
    test('empty, long, path and separator names are refused', () {
      expect(validateObjectName('  '), ObjectNameProblem.empty);
      expect(validateObjectName('a' * 81), ObjectNameProblem.tooLong);
      for (final name in [
        'a/b',
        r'a\b',
        'a:b',
        'a*',
        'a?',
        'a"b',
        'a<b',
        'a|b',
        'Living — Sofa',
      ]) {
        expect(
          validateObjectName(name),
          ObjectNameProblem.invalidCharacters,
          reason: name,
        );
      }
      expect(validateObjectName('..'), ObjectNameProblem.reserved);
      expect(validateObjectName('Chair.'), ObjectNameProblem.reserved);
      expect(
        validateObjectName('sofa', taken: ['Sofa']),
        ObjectNameProblem.taken,
      );
      expect(validateObjectName(' Sofa 2 ', taken: ['Sofa']), isNull);
    });

    test('unique names count up', () {
      expect(uniqueObjectName('Sofa', ['Chair']), 'Sofa');
      expect(uniqueObjectName('Sofa', ['Sofa', 'sofa (2)']), 'Sofa (3)');
      expect(objectKey(' Sofa ', 'Living'), 'Living — Sofa');
      expect(objectKey('Sofa'), 'Sofa');
    });
  });

  group('saving a selection', () {
    final document = DocumentDefaults.createDocument(name: 'Source');

    test('one stroke is saved centered with its look', () {
      final stroke = _stroke('a', const [
        Offset(100, 100),
        Offset(140, 120),
        Offset(180, 100),
      ], rotation: 0.3);
      final selection = prepareObjectSelection(document, [stroke]);
      expect(selection.canSave, isTrue);
      final component = buildObjectComponent(selection);
      final saved = component.elements.single as PenElement;
      expect(saved.id, isNot('a'));
      expect(saved.property, stroke.property);
      expect(saved.rotation, closeTo(stroke.rotation, 1e-9));
      // Moved, not scaled: the same shape around the origin.
      final before = _points([stroke]);
      final after = _points([saved]);
      expect(after.width, closeTo(before.width, 1e-6));
      expect(after.height, closeTo(before.height, 1e-6));
      expect(
        after.center - before.center,
        offsetMoreOrLessEquals(-selection.rect.center, epsilon: 1e-6),
      );
      expect(selection.rect.center, isNot(Offset.zero));
      // The drawing's element is unchanged.
      expect(stroke.points.first.x, 100);
    });

    test('several strokes and shapes keep their order and distances', () {
      final elements = <PadElement>[
        _stroke('red', const [Offset(0, 0), Offset(50, 10)]),
        _rect('blue', const Offset(20, 20), const Offset(80, 60)),
        _stroke(
          'green',
          const [Offset(10, 70), Offset(90, 70)],
          color: 0xFF43A047,
          width: 12,
        ),
        PadElement.polygon(
          id: 'poly',
          points: const [
            PolygonPoint(0, 0),
            PolygonPoint(30, 0),
            PolygonPoint(15, 20),
          ],
        ),
      ];
      final selection = prepareObjectSelection(document, elements);
      expect(selection.canSave, isTrue);
      final saved = buildObjectComponent(selection).elements;
      expect(saved.map((e) => e.runtimeType), [
        PenElement,
        ShapeElement,
        PenElement,
        PolygonElement,
      ]);
      expect((saved[2] as PenElement).property.strokeWidth, 12);
      expect(
        (saved[2] as PenElement).property.paint,
        const ElementPaint.solid(color: SRGBColor(0xFF43A047)),
      );
      // Relative positions stay: red's first point to blue's corner.
      final red = saved[0] as PenElement;
      final blue = saved[1] as ShapeElement;
      expect(blue.firstPosition.x - red.points.first.x, 20);
      expect(blue.firstPosition.y - red.points.first.y, 20);
      expect({for (final e in saved) e.id}, hasLength(4));
    });

    test('text, PDF pages and tables are refused with the reason', () {
      final selection = prepareObjectSelection(document, [
        _stroke('a', const [Offset(0, 0), Offset(10, 10)]),
        PadElement.text(
          id: 't',
          area: const text.TextArea(paragraph: text.TextParagraph()),
        ),
      ]);
      expect(selection.canSave, isFalse);
      expect(selection.problem, ObjectSelectionProblem.unsupported);
      expect(selection.unsupported, {UnsupportedObjectKind.text});
      expect(
        prepareObjectSelection(document, const []).problem,
        ObjectSelectionProblem.empty,
      );
    });

    test('an image of the drawing is copied into the object', () {
      var source = document;
      source = source.setAsset('images/dot.png', _png);
      final image = PadElement.image(
        id: 'img',
        source: 'images/dot.png',
        width: 10,
        height: 10,
        position: const Point(5.0, 5.0),
      );
      final selection = prepareObjectSelection(source, [image]);
      expect(selection.canSave, isTrue);
      expect(selection.packagedAssets, 1);
      final saved = buildObjectComponent(selection).elements.single;
      final uri = Uri.parse((saved as ImageElement).source);
      expect(uri.data!.mimeType, 'image/png');
      expect(uri.data!.contentAsBytes(), _png);
      // The drawing still uses its own asset.
      expect((image as ImageElement).source, 'images/dot.png');
    });

    test('a missing or linked image is refused instead of saved broken', () {
      for (final source in [
        'images/missing.png',
        'https://example.com/a.png',
      ]) {
        final selection = prepareObjectSelection(document, [
          PadElement.image(source: source, width: 10, height: 10),
        ]);
        expect(
          selection.problem,
          ObjectSelectionProblem.missingAsset,
          reason: source,
        );
      }
    });

    test('image types are recognized', () {
      expect(imageMimeType(_png), 'image/png');
      expect(
        imageMimeType(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0])),
        'image/jpeg',
      );
      expect(
        imageMimeType(Uint8List.fromList(utf8.encode('GIF89a'))),
        'image/gif',
      );
      expect(
        imageMimeType(Uint8List.fromList(utf8.encode('RIFF0000WEBPVP8 '))),
        'image/webp',
      );
    });

    test('thin and zero-size selections still get a preview area', () {
      final line = objectThumbnailArea(const Rect.fromLTWH(0, 0, 200, 0));
      expect(line.height, greaterThanOrEqualTo(kObjectThumbnailMinSide));
      expect(line.width, greaterThan(200));
      final dot = objectThumbnailArea(Rect.zero);
      expect(dot.width, greaterThanOrEqualTo(kObjectThumbnailMinSide));
      expect(dot.center, Offset.zero);
    });

    test('a saved object is placed as independent copies', () {
      final selection = prepareObjectSelection(document, [
        _stroke('a', const [Offset(0, 0), Offset(40, 0)]),
      ]);
      final component = buildObjectComponent(selection);
      final first = placeComponentAt(component, const Offset(100, 100));
      final second = placeComponentAt(component, const Offset(100, 100));
      expect(first.single.id, isNot(second.single.id));
      expect(first.single.id, isNot(component.elements.single.id));
      final moved = (first.single as PenElement).copyWith(
        property: const PenProperty(strokeWidth: 30),
      );
      expect(moved.property.strokeWidth, 30);
      expect((second.single as PenElement).property.strokeWidth, 6);
    });
  });

  group('the pack manager', () {
    late MockButterflyFileSystem fileSystem;
    late ObjectPackManager manager;
    final component = ButterflyComponent(
      elements: [
        _stroke('a', const [Offset(-10, 0), Offset(10, 0)]),
      ],
    );

    setUp(() {
      fileSystem = MockButterflyFileSystem();
      manager = ObjectPackManager(fileSystem);
    });

    test('a new pack is empty, listed, and kept apart from others', () async {
      final mine = await manager.createPack(
        name: 'Mine',
        description: 'My sketches',
        author: 'Me',
      );
      final again = await manager.createPack(name: 'Mine');
      expect(again.id, isNot(mine.id));
      final packs = await manager.listPacks();
      expect(packs.map((p) => p.id), containsAll([mine.id, again.id]));
      final stored = packs.firstWhere((p) => p.id == mine.id);
      expect(stored.objectCount, 0);
      expect(stored.metadata!.description, 'My sketches');
      expect(stored.metadata!.author, 'Me');
      expect(stored.metadata!.type, NoteFileType.pack);
      // Empty packs are offered as destinations.
      expect(
        (await manager.listEditablePacks()).map((p) => p.id),
        contains(mine.id),
      );
    });

    test('saving persists and is read back by a new manager', () async {
      final pack = await manager.createPack(name: 'Mine');
      await manager.saveObject(pack.id, 'Trees — Oak', component);
      final reopened = await ObjectPackManager(fileSystem).getPack(pack.id);
      expect(reopened!.objectKeys, ['Trees — Oak']);
      final loaded = await loadObjectPacks(fileSystem, bundled: const []);
      final entry = loaded.firstWhere((p) => p.id == pack.id).objects.single;
      expect(entry.name, 'Oak');
      expect(entry.category, 'Trees');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(kObjectLastSavePackKey), pack.id);
      expect(prefs.getString(kObjectLastSaveCategoryKey), 'Trees');
      // Never overwrites.
      await expectLater(
        manager.saveObject(pack.id, 'Trees — Oak', component),
        throwsStateError,
      );
    });

    test('the library is told about every change', () async {
      final before = objectLibraryChanges.value;
      final pack = await manager.createPack(name: 'Mine');
      await manager.saveObject(pack.id, 'Oak', component);
      expect(objectLibraryChanges.value, before + 2);
    });

    test('renaming and changing category keep favorite and history', () async {
      final pack = await manager.createPack(name: 'Mine');
      await manager.saveObject(pack.id, 'Oak', component);
      final favorites = await ObjectFavorites.load();
      await favorites.replaceFavorites(['${pack.id}|Oak']);
      await ObjectHistory.recordPlacement('${pack.id}|Oak');

      await manager.renameObject(pack.id, 'Oak', 'Old oak');
      await manager.renameObject(pack.id, 'Old oak', 'Trees — Old oak');

      final stored = await manager.getPack(pack.id);
      expect(stored!.objectKeys, ['Trees — Old oak']);
      expect(
        stored.data.getComponent('Trees — Old oak')!.elements,
        hasLength(1),
      );
      expect((await ObjectFavorites.load()).favorites, [
        '${pack.id}|Trees — Old oak',
      ]);
      final history = await ObjectHistory.load();
      expect(history.recent, ['${pack.id}|Trees — Old oak']);
      expect(history.usageOf('${pack.id}|Trees — Old oak'), 1);
    });

    test('a duplicate gets a free name and no favorite or history', () async {
      final pack = await manager.createPack(name: 'Mine');
      await manager.saveObject(pack.id, 'Trees — Oak', component);
      await (await ObjectFavorites.load()).replaceFavorites([
        '${pack.id}|Trees — Oak',
      ]);
      final first = await manager.duplicateObject(pack.id, 'Trees — Oak');
      final second = await manager.duplicateObject(pack.id, 'Trees — Oak');
      expect(first, 'Trees — Oak (2)');
      expect(second, 'Trees — Oak (3)');
      expect((await ObjectFavorites.load()).favorites, [
        '${pack.id}|Trees — Oak',
      ]);
    });

    test('deleting an object forgets its favorite and history', () async {
      final pack = await manager.createPack(name: 'Mine');
      await manager.saveObject(pack.id, 'Oak', component);
      await (await ObjectFavorites.load()).replaceFavorites(['${pack.id}|Oak']);
      await ObjectHistory.recordPlacement('${pack.id}|Oak');
      await manager.deleteObject(pack.id, 'Oak');
      expect((await manager.getPack(pack.id))!.objectCount, 0);
      expect((await ObjectFavorites.load()).favorites, isEmpty);
      final history = await ObjectHistory.load();
      expect(history.recent, isEmpty);
      expect(history.usage, isEmpty);
    });

    test(
      'copying to another pack numbers a clash and keeps the original',
      () async {
        final a = await manager.createPack(name: 'A');
        final b = await manager.createPack(name: 'B');
        await manager.saveObject(a.id, 'Oak', component);
        await manager.saveObject(b.id, 'Oak', component);
        final key = await manager.copyObjectToPack(a.id, 'Oak', b.id);
        expect(key, 'Oak (2)');
        expect((await manager.getPack(a.id))!.objectKeys, ['Oak']);
        expect(
          (await manager.getPack(b.id))!.objectKeys,
          containsAll(['Oak', 'Oak (2)']),
        );
      },
    );

    test('replacing keeps name, favorite and history', () async {
      final pack = await manager.createPack(name: 'Mine');
      await manager.saveObject(pack.id, 'Trees — Oak', component);
      await (await ObjectFavorites.load()).replaceFavorites([
        '${pack.id}|Trees — Oak',
      ]);
      await ObjectHistory.recordPlacement('${pack.id}|Trees — Oak');
      final replacement = ButterflyComponent(
        elements: [_rect('r', const Offset(-5, -5), const Offset(5, 5))],
        thumbnail: _png,
      );
      await manager.replaceObject(pack.id, 'Trees — Oak', replacement);
      final stored = (await manager.getPack(pack.id))!.data
          .getComponent('Trees — Oak')!;
      expect(stored.elements.single, isA<ShapeElement>());
      expect(stored.thumbnail, _png);
      expect((await ObjectFavorites.load()).favorites, [
        '${pack.id}|Trees — Oak',
      ]);
      expect((await ObjectHistory.load()).usageOf('${pack.id}|Trees — Oak'), 1);
    });

    test('editing a pack keeps its file, so its references stay', () async {
      final pack = await manager.createPack(name: 'Mine');
      final edited = await manager.updatePackInfo(
        pack.id,
        name: 'Sketches',
        description: 'Ideas',
        author: 'Me',
      );
      expect(edited.id, pack.id);
      final stored = (await manager.getPack(pack.id))!;
      expect(stored.name, 'Sketches');
      expect(stored.metadata!.description, 'Ideas');
    });

    test(
      'a duplicated pack is independent and starts without favorites',
      () async {
        final pack = await manager.createPack(name: 'Mine');
        await manager.saveObject(pack.id, 'Oak', component);
        await (await ObjectFavorites.load()).replaceFavorites([
          '${pack.id}|Oak',
        ]);
        final copy = await manager.duplicatePack(pack.id);
        expect(copy.id, isNot(pack.id));
        expect(copy.name, 'Mine (2)');
        expect(copy.objectKeys, ['Oak']);
        await manager.deleteObject(copy.id, 'Oak');
        expect((await manager.getPack(pack.id))!.objectKeys, ['Oak']);
        expect((await ObjectFavorites.load()).favorites, ['${pack.id}|Oak']);
      },
    );

    test('deleting a pack forgets it; the core pack is protected', () async {
      final pack = await manager.createPack(name: 'Mine');
      await manager.saveObject(pack.id, 'Oak', component);
      await (await ObjectFavorites.load()).replaceFavorites(['${pack.id}|Oak']);
      await manager.deletePack(pack.id);
      expect(await manager.getPack(pack.id), isNull);
      expect((await ObjectFavorites.load()).favorites, isEmpty);

      final system = fileSystem.buildDefaultPackSystem();
      await system.initialize();
      await system.updateFile(kCorePackFileName, DocumentDefaults.createPack());
      await expectLater(
        manager.deletePack(kCorePackFileName),
        throwsStateError,
      );
      await expectLater(
        manager.saveObject(kCorePackFileName, 'Oak', component),
        throwsStateError,
      );
      expect(await manager.getPack(kCorePackFileName), isNotNull);
    });
  });

  group('importing and exporting packs', () {
    NoteData packWith(String name, Map<String, ButterflyComponent> objects) {
      var pack = DocumentDefaults.createPack();
      pack = pack.setMetadata(pack.getMetadata()!.copyWith(name: name));
      for (final MapEntry(:key, :value) in objects.entries) {
        pack = pack.setComponent(key, value);
      }
      return pack;
    }

    final oak = ButterflyComponent(
      elements: [
        _stroke('a', const [Offset(-10, 0), Offset(10, 5)]),
        _rect('b', const Offset(-4, -4), const Offset(4, 4)),
      ],
      thumbnail: _png,
    );

    test('a valid pack is accepted with its details', () {
      final check = checkObjectPackImport(
        packWith('Trees', {'Oak': oak}).exportAsBytes(),
      );
      expect(check.problem, isNull);
      expect(check.pack!.getComponents(), ['Oak']);
    });

    test('drawings, junk, unsafe paths and broken objects are refused', () {
      expect(
        checkObjectPackImport(
          DocumentDefaults.createDocument(name: 'Drawing').exportAsBytes(),
        ).problem,
        ObjectPackImportProblem.notAPack,
      );
      expect(
        checkObjectPackImport(Uint8List.fromList(utf8.encode('not a pack')))
            .problem,
        ObjectPackImportProblem.notAnArchive,
      );

      final pack = packWith('Trees', {'Oak': oak});
      final unsafe = Archive();
      for (final file in pack.archive.files) {
        unsafe.addFile(file);
      }
      final evil = utf8.encode('x');
      unsafe.addFile(ArchiveFile('../outside.txt', evil.length, evil));
      expect(
        checkObjectPackImport(ZipEncoder().encodeBytes(unsafe)).problem,
        ObjectPackImportProblem.unsafePaths,
      );

      final broken = pack.setAsset(
        '$kComponentsArchiveDirectory/Bad.json',
        utf8.encode('{"elements": 5}'),
      );
      expect(
        checkObjectPackImport(broken.exportAsBytes()).problem,
        ObjectPackImportProblem.malformedObjects,
      );
    });

    test(
      'exported packs import again unchanged; the ZIP has only them',
      () async {
        final fileSystem = MockButterflyFileSystem();
        final manager = ObjectPackManager(fileSystem);
        final trees = await manager.createPack(name: 'Trees', author: 'Me');
        await manager.saveObject(trees.id, 'Plants — Oak', oak);
        final other = await manager.createPack(name: 'Other');
        await manager.saveObject(other.id, 'Pine', oak);
        await manager.createPack(name: 'Not exported');

        final zip = ZipDecoder().decodeBytes(
          buildPacksZip([
            (await manager.getPack(trees.id))!,
            (await manager.getPack(other.id))!,
          ]),
        );
        expect(zip.files.map((f) => f.name), ['Trees.bfly', 'Other.bfly']);

        // Into an empty, separate library.
        final isolated = ObjectPackManager(MockButterflyFileSystem());
        final bytes = zip.files.first.content as List<int>;
        final check = checkObjectPackImport(Uint8List.fromList(bytes));
        final added = await isolated.addPack(check.pack!, name: 'Trees');
        final imported = added.data.getComponent('Plants — Oak')!;
        expect(
          imported.elements.map((e) => e.toJson()).toList(),
          oak.elements.map((e) => e.toJson()).toList(),
        );
        expect(imported.thumbnail, oak.thumbnail);
        expect(added.metadata!.author, 'Me');
        // Placing it gives editable strokes and shapes.
        final placed = placeComponentAt(imported, const Offset(50, 50));
        expect(placed.map((e) => e.runtimeType), [PenElement, ShapeElement]);
      },
    );

    test('an import never replaces an installed pack', () async {
      final fileSystem = MockButterflyFileSystem();
      final manager = ObjectPackManager(fileSystem);
      final installed = await manager.createPack(name: 'Trees');
      await manager.saveObject(installed.id, 'Mine', oak);
      final added = await manager.addPack(
        packWith('Trees', {'Oak': oak}),
        name: 'Trees',
      );
      expect(added.id, isNot(installed.id));
      expect((await manager.getPack(installed.id))!.objectKeys, ['Mine']);
    });
  });

  group('dialogs', () {
    late MockButterflyFileSystem fileSystem;
    late ObjectPackManager manager;

    setUp(() {
      fileSystem = MockButterflyFileSystem();
      manager = ObjectPackManager(fileSystem);
      _currentFileSystem = fileSystem;
    });

    Future<void> pumpOpener(
      WidgetTester tester,
      Future<void> Function(BuildContext context) open,
    ) async {
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              key: const ValueKey('open'),
              onPressed: () => open(context),
              child: const Text('Open'),
            ),
          ),
          fileSystem,
        ),
      );
      await tester.tap(_key('open'));
      await _settle(tester);
    }

    testWidgets('the save dialog checks the name and can make a pack', (
      tester,
    ) async {
      ObjectSaveTarget? result;
      await pumpOpener(tester, (context) async {
        result = await showSaveObjectDialog(context, manager: manager);
      });
      expect(_key('amaze-save-object-preview'), findsOneWidget);

      // No pack yet: save is off and a new pack is offered.
      await tester.enterText(_key('amaze-save-object-name'), 'Oak');
      await tester.pump();
      final save = tester.widget<ButtonStyleButton>(
        find.descendant(
          of: _key('amaze-save-object-save'),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      );
      expect(save.onPressed, isNull);

      await tester.tap(_key('amaze-save-object-new-pack'));
      await _settle(tester);
      await tester.enterText(_key('amaze-pack-info-name'), 'Sketches');
      await tester.tap(_key('amaze-pack-info-save'));
      await _settle(tester);
      expect(find.textContaining('Sketches'), findsWidgets);

      // An invalid name is explained, not saved.
      await tester.enterText(_key('amaze-save-object-name'), 'a/b');
      await tester.tap(_key('amaze-save-object-save'));
      await _settle(tester);
      expect(_key('amaze-save-object-name-error'), findsOneWidget);
      expect(result, isNull);

      await tester.enterText(_key('amaze-save-object-name'), 'Oak');
      await tester.enterText(_key('amaze-save-object-category'), 'Trees');
      await tester.tap(_key('amaze-save-object-save'));
      await _settle(tester);
      expect(result!.key, 'Trees — Oak');
      expect(
        (await tester.runAsync(manager.listPacks))!.map((p) => p.id),
        contains(result!.packId),
      );
    });

    testWidgets('the save dialog refuses a name the pack has', (tester) async {
      final pack = await manager.createPack(name: 'Mine');
      await manager.saveObject(
        pack.id,
        'Trees — Oak',
        const ButterflyComponent(),
      );
      ObjectSaveTarget? result;
      await pumpOpener(tester, (context) async {
        result = await showSaveObjectDialog(context, manager: manager);
      });
      // The last destination is chosen again, with its category.
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: _key('amaze-save-object-category'),
                matching: find.byType(TextField),
              ),
            )
            .controller!
            .text,
        'Trees',
      );
      await tester.enterText(_key('amaze-save-object-name'), 'oak');
      await tester.tap(_key('amaze-save-object-save'));
      await _settle(tester);
      expect(find.text('This name is already used here'), findsOneWidget);
      expect(result, isNull);
    });

    testWidgets('Manage Packs lists empty packs and protects built-in ones', (
      tester,
    ) async {
      final empty = await manager.createPack(name: 'Empty one');
      final full = await manager.createPack(name: 'Full');
      await manager.saveObject(full.id, 'Oak', const ButterflyComponent());
      final bundled = ObjectPack(
        id: 'bundled:furniture',
        name: 'Furniture',
        editable: false,
        source: .bundled,
        objects: const [],
      );
      await pumpOpener(
        tester,
        (context) => showManagePacks(
          context,
          manager: manager,
          bundled: [bundled],
          hidden: {full.id},
          onSetHidden: (_, _) async {},
        ),
      );
      expect(_key(('amaze-manage-pack', empty.id)), findsOneWidget);
      expect(_key(('amaze-manage-pack-empty-hint', empty.id)), findsOneWidget);
      expect(_key(('amaze-manage-pack-hidden', full.id)), findsOneWidget);
      expect(
        _key(('amaze-manage-pack-protected', 'bundled:furniture')),
        findsOneWidget,
      );
      expect(_key(('amaze-manage-pack-protected', full.id)), findsNothing);

      // Protected packs offer no delete.
      await tester.tap(_key(('amaze-manage-pack-menu', 'bundled:furniture')));
      await _settle(tester);
      expect(
        _key(('amaze-manage-pack-delete', 'bundled:furniture')),
        findsNothing,
      );
      await tester.tap(_key(('amaze-manage-pack-menu', 'bundled:furniture')));
      await _settle(tester);

      // Deleting asks with the name and count, and says drawings keep art.
      await tester.tap(_key(('amaze-manage-pack-menu', full.id)));
      await _settle(tester);
      await tester.tap(_key(('amaze-manage-pack-delete', full.id)));
      await _settle(tester);
      expect(
        find.text(
          'Delete “Full” and its object? Artwork already placed in drawings '
          'stays.',
        ),
        findsOneWidget,
      );
      await tester.tap(_key('amaze-objects-confirm-ok'));
      await _settle(tester);
      expect(_key(('amaze-manage-pack', full.id)), findsNothing);
      expect(await tester.runAsync(() => manager.getPack(full.id)), isNull);
    });

    testWidgets('an import with a taken name becomes a copy or is cancelled', (
      tester,
    ) async {
      await manager.createPack(name: 'Trees');
      var pack = DocumentDefaults.createPack();
      pack = pack.setMetadata(
        pack.getMetadata()!.copyWith(name: 'Trees', author: 'Someone'),
      );
      final bytes = pack
          .setComponent('Oak', const ButterflyComponent())
          .exportAsBytes();

      PersonalPack? added;
      await pumpOpener(tester, (context) async {
        added = await importPackBytesFlow(context, manager, bytes);
      });
      expect(_key('amaze-import-pack-dialog'), findsOneWidget);
      expect(find.text('Someone'), findsOneWidget);
      expect(find.text('1 object'), findsOneWidget);
      await tester.tap(_key('amaze-import-pack-ok'));
      await _settle(tester);
      expect(_key('amaze-import-conflict-dialog'), findsOneWidget);
      await tester.tap(_key('amaze-import-conflict-cancel'));
      await _settle(tester);
      expect(added, isNull);
      expect(await tester.runAsync(manager.listPacks), hasLength(1));

      await tester.tap(_key('open'));
      await _settle(tester);
      await tester.tap(_key('amaze-import-pack-ok'));
      await _settle(tester);
      await tester.tap(_key('amaze-import-conflict-copy'));
      await _settle(tester);
      expect(added!.name, 'Trees (2)');
      expect(await tester.runAsync(manager.listPacks), hasLength(2));
    });

    testWidgets('a broken file is refused and nothing changes', (tester) async {
      await manager.createPack(name: 'Trees');
      await pumpOpener(tester, (context) async {
        await importPackBytesFlow(
          context,
          manager,
          DocumentDefaults.createDocument(name: 'Drawing').exportAsBytes(),
        );
      });
      expect(
        find.textContaining('This file is a drawing, not an object pack.'),
        findsOneWidget,
      );
      expect(await tester.runAsync(manager.listPacks), hasLength(1));
    });
  });

  group('the Objects panel', () {
    late MockButterflyFileSystem fileSystem;
    late ObjectPackManager manager;

    setUp(() {
      fileSystem = MockButterflyFileSystem();
      manager = ObjectPackManager(fileSystem);
      _currentFileSystem = fileSystem;
    });

    Future<void> pumpPanel(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          ObjectLibraryPanel(
            editable: true,
            onClose: () {},
            onPlace: (_) {},
            loadPackReport: () =>
                loadObjectPacksReporting(fileSystem, bundled: const []),
          ),
          fileSystem,
        ),
      );
      await _pumpUntil(tester, _loaded);
    }

    testWidgets('the menu offers the pack actions', (tester) async {
      await pumpPanel(tester);
      await tester.tap(_key('amaze-objects-options'));
      await _settle(tester);
      for (final key in [
        'amaze-objects-create-pack',
        'amaze-objects-manage-packs',
        'amaze-objects-import-pack',
        'amaze-objects-export-packs',
      ]) {
        expect(_key(key), findsOneWidget, reason: key);
      }
    });

    testWidgets('a saved object shows up at once and can be found', (
      tester,
    ) async {
      final pack = await manager.createPack(name: 'Sketches');
      await pumpPanel(tester);
      expect(_key(('amaze-object', pack.id, 'Trees — Oak')), findsNothing);

      await tester.runAsync(
        () => manager.saveObject(
          pack.id,
          'Trees — Oak',
          ButterflyComponent(
            elements: [
              _stroke('a', const [Offset(-10, 0), Offset(10, 0)]),
            ],
          ),
        ),
      );
      await _pumpUntil(
        tester,
        () =>
            _key(('amaze-object', pack.id, 'Trees — Oak'))
                .evaluate()
                .isNotEmpty,
      );
      expect(_key(('amaze-object', pack.id, 'Trees — Oak')), findsOneWidget);

      await tester.enterText(_key('amaze-objects-search'), 'oak');
      await _settle(tester);
      expect(_key(('amaze-object', pack.id, 'Trees — Oak')), findsOneWidget);
    });

    testWidgets('own objects can be renamed from their info', (tester) async {
      final pack = await manager.createPack(name: 'Sketches');
      await manager.saveObject(
        pack.id,
        'Oak',
        ButterflyComponent(
          elements: [
            _stroke('a', const [Offset(-10, 0), Offset(10, 0)]),
          ],
        ),
      );
      await pumpPanel(tester);
      await tester.tap(_key(('amaze-object-info', pack.id, 'Oak')));
      await _settle(tester);
      expect(_key('amaze-object-info-place'), findsOneWidget);
      await tester.tap(_key('amaze-object-info-more'));
      await _settle(tester);
      for (final id in ['rename', 'duplicate', 'category', 'copy', 'delete']) {
        expect(_key(('amaze-object-info-action', id)), findsOneWidget);
      }
      await tester.tap(_key(('amaze-object-info-action', 'rename')));
      await _settle(tester);
      await tester.enterText(_key('amaze-object-rename-name'), 'Old oak');
      await tester.tap(_key('amaze-object-rename-save'));
      await _pumpUntil(
        tester,
        () => _key(('amaze-object', pack.id, 'Old oak')).evaluate().isNotEmpty,
      );
      expect(_key(('amaze-object', pack.id, 'Old oak')), findsOneWidget);
      expect(_key(('amaze-object', pack.id, 'Oak')), findsNothing);
    });

    testWidgets('built-in objects have no edit actions', (tester) async {
      final system = fileSystem.buildDefaultPackSystem();
      await system.initialize();
      await system.updateFile(
        kCorePackFileName,
        DocumentDefaults.createPack().setComponent(
          'Oak',
          ButterflyComponent(
            elements: [
              _stroke('a', const [Offset(-10, 0), Offset(10, 0)]),
            ],
          ),
        ),
      );
      await pumpPanel(tester);
      await tester.tap(_key(('amaze-object-info', kCorePackFileName, 'Oak')));
      await _settle(tester);
      expect(_key('amaze-object-info-more'), findsNothing);
    });
  });
}
