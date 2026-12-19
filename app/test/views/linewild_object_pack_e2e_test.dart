import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:butterfly/actions/shortcuts.dart';
import 'package:butterfly/api/file_system.dart';
import 'package:butterfly/api/open.dart';
import 'package:butterfly/bloc/document_bloc.dart';
import 'package:butterfly/cubits/settings.dart';
import 'package:butterfly/models/defaults.dart';
import 'package:butterfly/services/font.dart';
import 'package:butterfly/src/generated/i18n/app_localizations.dart';
import 'package:butterfly/theme.dart';
import 'package:butterfly/views/main.dart';
import 'package:butterfly/views/amaze/objects/object_history.dart';
import 'package:butterfly/views/amaze/objects/object_pack_actions.dart';
import 'package:butterfly/views/amaze/objects/object_pack_manager.dart';
import 'package:butterfly/views/amaze/objects/object_placement.dart';
import 'package:butterfly/views/amaze/shell.dart';
import 'package:butterfly_api/butterfly_api.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lw_file_system/lw_file_system.dart';
import 'package:lw_sysapi/lw_sysapi.dart';
import 'package:material_leap/material_leap.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/mocks.dart';

const _dockButton = ValueKey('amaze-dock-objects');

class _Observer extends BlocObserver {
  DocumentBloc? bloc;
  final events = <Object?>[];

  @override
  void onCreate(BlocBase<dynamic> bloc) {
    super.onCreate(bloc);
    if (bloc is DocumentBloc) this.bloc = bloc;
  }

  @override
  void onEvent(Bloc<dynamic, dynamic> bloc, Object? event) {
    super.onEvent(bloc, event);
    if (bloc is DocumentBloc) events.add(event);
  }
}

/// Finds the widget keyed with [value], whatever the key's type argument.
Finder _key(Object value) => find.byWidgetPredicate(
  (widget) =>
      widget.key is ValueKey && (widget.key! as ValueKey).value == value,
);

PenElement _stroke(String id, List<Offset> points, int color, double width) =>
    PadElement.pen(
      id: id,
      points: [for (final p in points) PathPoint(p.dx, p.dy)],
      property: PenProperty(
        strokeWidth: width,
        paint: ElementPaint.solid(color: SRGBColor(color)),
      ),
    ) as PenElement;

/// A small multicolored flower: a green stem, a red and a yellow petal.
List<PenElement> _flower() => [
  _stroke(
    'stem',
    const [Offset(300, 400), Offset(302, 340), Offset(300, 280)],
    0xFF2E7D32,
    6,
  ),
  _stroke(
    'petal-red',
    const [Offset(300, 280), Offset(270, 250), Offset(300, 230)],
    0xFFE53935,
    10,
  ),
  _stroke(
    'petal-yellow',
    const [Offset(300, 280), Offset(330, 250), Offset(300, 230)],
    0xFFFDD835,
    10,
  ),
];

void main() {
  late MockSettingsCubit settingsCubit;
  late MockButterflyFileSystem fileSystem;
  late WindowCubit windowCubit;
  GoRouter? router;
  late _Observer observer;
  late BlocObserver previousObserver;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerFallbackValue(AssetLocation.empty);
    SharedPreferences.setMockInitialValues({});
    await keybinder.ready;
    FlutterSecureStorage.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('window_manager'), (
          call,
        ) async {
          return switch (call.method) {
            'isMaximized' ||
            'isMinimized' ||
            'isFullScreen' ||
            'isPreventClose' ||
            'isAlwaysOnTop' ||
            'isSkipTaskbar' => false,
            _ => null,
          };
        });
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({'amaze.toolWheel.diameter': 320.0});
    ObjectHistory.resetForTest();
    settingsCubit = MockSettingsCubit();
    fileSystem = MockButterflyFileSystem(settingsCubit: settingsCubit);
    windowCubit = WindowCubit(fullScreen: false);
    observer = _Observer();
    previousObserver = Bloc.observer;
    Bloc.observer = observer;
    const settings = ButterflySettings(
      defaultTemplate: 'default',
      autosave: false,
      flags: [kAmazeShellFlag],
    );
    when(() => settingsCubit.state).thenReturn(settings);
    when(() => settingsCubit.stream).thenAnswer((_) => const Stream.empty());
    when(() => settingsCubit.getRemote(any())).thenReturn(null);
    when(() => settingsCubit.addRecentHistory(any())).thenAnswer((_) async {});
  });

  tearDown(() async {
    Bloc.observer = previousObserver;
    router?.dispose();
    await windowCubit.close();
  });

  /// Pumps until [condition], letting real work (pack storage, rendering)
  /// finish between frames. The mock pack storage only finishes listing
  /// files in real time, so each round lists them once outside fake time.
  Future<void> pumpUntil(
    WidgetTester tester,
    bool Function() condition,
    String description,
  ) async {
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      await tester.runAsync(() async {
        final system = fileSystem.buildDefaultPackSystem();
        await system.initialize();
        await system.getFiles();
        await Future<void>.delayed(const Duration(milliseconds: 2));
      });
      if (condition()) return;
    }
    fail('Timed out waiting for $description');
  }

  Widget buildApp(NoteData document, String path) {
    router?.dispose();
    router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(
            body: Center(
              child: TextButton(
                key: const ValueKey('open-document'),
                onPressed: () => openFile(
                  context,
                  true,
                  AssetLocation.local(path),
                  document,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
          routes: [
            GoRoute(
              name: 'local',
              path: 'local/:path(.*)',
              builder: (context, state) => ProjectPage(
                data: state.extra ?? document,
                location: AssetLocation.local(
                  state.pathParameters['path'] ?? '',
                ),
              ),
            ),
          ],
        ),
      ],
    );
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<ButterflyFileSystem>.value(value: fileSystem),
        RepositoryProvider<FontService>(
          create: (context) => FontService(fileSystem),
        ),
        RepositoryProvider<ClipboardManager>.value(
          value: UnsupportedClipboardManager(),
        ),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SettingsCubit>.value(value: settingsCubit),
          BlocProvider<WindowCubit>.value(value: windowCubit),
        ],
        child: MaterialApp.router(
          key: ValueKey(path),
          routerConfig: router,
          debugShowCheckedModeBanner: false,
          theme: getThemeData('', false),
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            LeapLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
  }

  DocumentLoadSuccess state() => observer.bloc!.state as DocumentLoadSuccess;

  Future<void> openDrawing(WidgetTester tester, String name) async {
    final previous = observer.bloc;
    final document = DocumentDefaults.createDocument(name: name);
    await tester.pumpWidget(buildApp(document, '$name.bfly'));
    await tester.tap(find.byKey(const ValueKey('open-document')));
    await pumpUntil(
      tester,
      () =>
          !identical(observer.bloc, previous) &&
          observer.bloc?.state is DocumentLoadSuccess,
      'drawing $name',
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a drawn object goes into a new pack, is placed twice, exported, '
      'imported elsewhere and deleted, and drawings keep their art', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final manager = ObjectPackManager(fileSystem);

    // 1. Draw a multicolored object.
    await openDrawing(tester, 'Garden');
    final flower = _flower();
    // Unselected black artwork crossing the flower must stay out of its
    // preview.
    final crossing = _stroke(
      'crossing',
      const [Offset(250, 300), Offset(350, 260)],
      0xFF000000,
      14,
    );
    observer.bloc!.add(
      ElementsCreated(
        [...flower, crossing],
        pageName: state().pageName,
        layer: state().currentLayer,
      ),
    );
    await pumpUntil(
      tester,
      () => state().page.content.length == flower.length + 1,
      'drawing',
    );
    final drawn = state().page.content.map((e) => e.toJson()).toList();

    // 2. Select its strokes and save them into a new personal pack.
    final renderers = observer.bloc!.editorController.rendererCubit.renderers
        .where((r) => flower.any((e) => e.id == r.element.id))
        .toList();
    expect(renderers, hasLength(3));
    final eventsBefore = observer.events.length;
    final host = tester.element(find.byKey(_dockButton));
    var saved = false;
    final saving = saveSelectionAsObject(
      host,
      observer.bloc!,
      renderers,
    ).then((value) => saved = value);
    await pumpUntil(
      tester,
      () =>
          _key('amaze-save-object-dialog').evaluate().isNotEmpty &&
          find.byType(LinearProgressIndicator).evaluate().isEmpty,
      'save dialog',
    );
    await tester.tap(_key('amaze-save-object-new-pack'));
    await pumpUntil(
      tester,
      () => _key('amaze-pack-info-dialog').evaluate().isNotEmpty,
      'pack dialog',
    );
    await tester.enterText(_key('amaze-pack-info-name'), 'My garden');
    await tester.tap(_key('amaze-pack-info-save'));
    await pumpUntil(
      tester,
      () =>
          _key('amaze-pack-info-dialog').evaluate().isEmpty &&
          find.byType(LinearProgressIndicator).evaluate().isEmpty,
      'new pack',
    );
    await tester.enterText(_key('amaze-save-object-name'), 'Flower');
    await tester.enterText(_key('amaze-save-object-category'), 'Plants');
    await tester.tap(_key('amaze-save-object-save'));
    await pumpUntil(tester, () => saved, 'save');
    await saving;

    // The drawing is unchanged and got no history step.
    expect(state().page.content.map((e) => e.toJson()).toList(), drawn);
    expect(observer.events.length, eventsBefore);

    final pack = (await tester.runAsync(manager.listEditablePacks))!
        .singleWhere((p) => p.name == 'My garden');
    expect(pack.objectKeys, ['Plants — Flower']);
    final stored = pack.data.getComponent('Plants — Flower')!;
    expect(stored.elements, hasLength(3));
    expect(
      [for (final e in stored.elements) (e as PenElement).property.paint],
      [for (final e in flower) e.property.paint],
    );
    expect(stored.thumbnail, isNotNull, reason: 'a preview is stored');
    final (width, height, dark, colored) = (await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(stored.thumbnail!);
      final image = (await codec.getNextFrame()).image;
      final pixels = (await image.toByteData())!.buffer.asUint8List();
      var dark = 0, colored = 0;
      for (var i = 0; i < pixels.length; i += 4) {
        final (r, g, b, a) = (
          pixels[i],
          pixels[i + 1],
          pixels[i + 2],
          pixels[i + 3],
        );
        if (a < 200) continue;
        if (r < 40 && g < 40 && b < 40) {
          dark++;
        } else {
          colored++;
        }
      }
      return (image.width, image.height, dark, colored);
    }))!;
    expect(width > height, isFalse, reason: 'a tall flower stays tall');
    expect(height, lessThanOrEqualTo(640));
    expect(colored, greaterThan(0), reason: 'the flower is drawn');
    expect(dark, 0, reason: 'the unselected black stroke is left out');
    final favoriteId = '${pack.id}|Plants — Flower';

    // 3. Close and reopen the library: the object is there.
    final tile = _key(('amaze-object', pack.id, 'Plants — Flower'));
    await tester.tap(find.byKey(_dockButton));
    await pumpUntil(tester, () => tile.evaluate().isNotEmpty, 'tile');
    await tester.tap(find.byKey(_dockButton));
    await tester.pumpAndSettle();
    expect(tile, findsNothing);
    await tester.tap(find.byKey(_dockButton));
    await pumpUntil(tester, () => tile.evaluate().isNotEmpty, 'tile again');

    // 4. Place it twice into another drawing.
    await openDrawing(tester, 'Plan');
    expect(state().page.content, isEmpty);
    await tester.tap(find.byKey(_dockButton));
    await pumpUntil(tester, () => tile.evaluate().isNotEmpty, 'tile in plan');
    await tester.tap(tile);
    await pumpUntil(tester, () => state().page.content.length == 3, 'first');
    await tester.scrollUntilVisible(
      tile,
      80,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('amaze-object-library')),
            matching: find.byType(Scrollable),
          )
          .last,
    );
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await pumpUntil(tester, () => state().page.content.length == 6, 'second');
    await tester.pumpAndSettle();
    final first = state().page.content.take(3).toList();
    final second = state().page.content.skip(3).toList();
    expect(
      {...first.map((e) => e.id), ...second.map((e) => e.id)},
      hasLength(6),
      reason: 'every placement has its own elements',
    );
    // Both placements look like the saved flower.
    for (final placement in [first, second]) {
      expect(
        [for (final e in placement) (e as PenElement).property.paint],
        [for (final e in flower) e.property.paint],
      );
    }
    // Usage is counted once per confirmed placement.
    await pumpUntil(
      tester,
      () => ObjectHistory.changes.value.usageOf(favoriteId) == 2,
      'usage',
    );

    // 5. Changing the first placement leaves the second alone.
    final secondBefore = second.map((e) => e.toJson()).toList();
    observer.bloc!.add(
      ElementsChanged({
        for (final element in first)
          element.id!: [
            (element as PenElement).copyWith(
              property: element.property.copyWith(
                paint: const ElementPaint.solid(color: SRGBColor(0xFF000000)),
              ),
            ),
          ],
      }, pageName: state().pageName),
    );
    await pumpUntil(
      tester,
      () => state().page.content
          .whereType<PenElement>()
          .where(
            (e) =>
                e.property.paint ==
                const ElementPaint.solid(color: SRGBColor(0xFF000000)),
          )
          .isNotEmpty,
      'change',
    );
    expect(
      state().page.content
          .where((e) => second.any((s) => s.id == e.id))
          .map((e) => e.toJson())
          .toList(),
      secondBefore,
    );

    // 6. Each step undoes and redoes on its own.
    observer.bloc!.sendUndo();
    await pumpUntil(
      tester,
      () => state().page.content.whereType<PenElement>().every(
        (e) => e.property.paint != const ElementPaint.solid(),
      ),
      'undo change',
    );
    observer.bloc!.sendUndo();
    await pumpUntil(tester, () => state().page.content.length == 3, 'undo');
    observer.bloc!.sendRedo();
    await pumpUntil(tester, () => state().page.content.length == 6, 'redo');

    // 7. Export the pack and import it into a separate library.
    final exported = (await tester.runAsync(() => manager.getPack(pack.id)))!;
    final zip = ZipDecoder().decodeBytes(buildPacksZip([exported]));
    expect(zip.files.map((f) => f.name), ['My garden.bfly']);
    final isolated = ObjectPackManager(MockButterflyFileSystem());
    final check = checkObjectPackImport(
      Uint8List.fromList(zip.files.single.content as List<int>),
    );
    expect(check.problem, isNull);
    final imported = (await tester.runAsync(
      () => isolated.addPack(check.pack!, name: 'My garden'),
    ))!;
    final copy = imported.data.getComponent('Plants — Flower')!;
    expect(
      copy.elements.map((e) => e.toJson()).toList(),
      stored.elements.map((e) => e.toJson()).toList(),
      reason: 'same geometry and look',
    );
    expect(copy.thumbnail, stored.thumbnail);
    final placedCopy = placeComponentAt(copy, const Offset(10, 10));
    expect(placedCopy, everyElement(isA<PenElement>()), reason: 'editable');

    // 8. Delete the library object: placed artwork stays.
    final placed = state().page.content.map((e) => e.toJson()).toList();
    await tester.runAsync(
      () => manager.deleteObject(pack.id, 'Plants — Flower'),
    );
    await pumpUntil(tester, () => tile.evaluate().isEmpty, 'tile removed');
    expect(state().page.content.map((e) => e.toJson()).toList(), placed);
    expect(ObjectHistory.changes.value.usageOf(favoriteId), 0);
    expect(tester.takeException(), isNull);
  });
}
