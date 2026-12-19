import 'dart:convert';
import 'dart:io';

import 'package:butterfly/api/file_system.dart';
import 'package:butterfly/cubits/settings.dart';
import 'package:butterfly/settings/home.dart';
import 'package:butterfly/src/generated/i18n/app_localizations.dart';
import 'package:butterfly/theme.dart';
import 'package:butterfly/theme/components/components.dart';
import 'package:butterfly/views/home/page.dart';
import 'package:butterfly/views/welcome.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_leap/l10n/leap_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/mocks.dart';

/// Goldens are recorded on Windows; text rasterizes differently elsewhere.
/// Regenerate with `flutter test --update-goldens test/theme`.
final _skip = !Platform.isWindows;

Future<void> _loadFonts() async {
  final manifest = await rootBundle.loadString('FontManifest.json');
  final families = jsonDecode(manifest) as List<dynamic>;
  for (final family in families.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(family['family'] as String);
    for (final font in (family['fonts'] as List).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}

void main() {
  late MockSettingsCubit settingsCubit;
  late MockButterflyFileSystem fileSystem;

  setUpAll(() async {
    registerFallbackValue(BannerVisibility.always);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('window_manager'),
          (call) async => switch (call.method) {
            'isMaximized' || 'isFullScreen' || 'isAlwaysOnTop' => false,
            _ => null,
          },
        );
    await _loadFonts();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    settingsCubit = MockSettingsCubit();
    fileSystem = MockButterflyFileSystem();
    when(() => settingsCubit.state).thenReturn(const ButterflySettings());
    when(() => settingsCubit.stream).thenAnswer((_) => const Stream.empty());
    when(() => settingsCubit.hasNewerVersion()).thenAnswer((_) async => false);
    when(() => settingsCubit.getRemote(any())).thenReturn(null);
  });

  Widget app(bool dark, Widget home) => MultiRepositoryProvider(
    providers: [
      RepositoryProvider<ButterflyFileSystem>.value(value: fileSystem),
    ],
    child: BlocProvider<SettingsCubit>.value(
      value: settingsCubit,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: getThemeData('', dark),
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          LeapLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      ),
    ),
  );

  Future<void> sized(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  for (final dark in [true, false]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('home gallery ($mode)', skip: _skip, (tester) async {
      await sized(tester, const Size(1280, 800));
      await tester.pumpWidget(app(dark, const HomePage()));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(HomePage),
        matchesGoldenFile('goldens/home_$mode.png'),
      );
    });

    testWidgets('settings ($mode)', skip: _skip, (tester) async {
      await sized(tester, const Size(1280, 800));
      await tester.pumpWidget(app(dark, const SettingsPage()));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(SettingsPage),
        matchesGoldenFile('goldens/settings_$mode.png'),
      );
    });

    testWidgets('dialog ($mode)', skip: _skip, (tester) async {
      await sized(tester, const Size(640, 420));
      await tester.pumpWidget(
        app(
          dark,
          Scaffold(
            body: Center(
              child: LwDialog(
                title: 'Export',
                onClose: () {},
                content: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: LwSpace.s,
                      children: [
                        LwChip(label: 'PNG', selected: true, onSelected: null),
                        LwChip(label: 'SVG', selected: false, onSelected: null),
                        LwChip(label: 'PDF', selected: false, onSelected: null),
                      ],
                    ),
                    SizedBox(height: LwSpace.l),
                    LwSlider(value: 0.6, onChanged: null),
                    LwSwitch(value: true, onChanged: null),
                  ],
                ),
                actions: [
                  LwButton.quiet(label: 'Cancel', onPressed: () {}),
                  LwButton.primary(label: 'Export', onPressed: () {}),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/dialog_$mode.png'),
      );
    });

    testWidgets('welcome ($mode)', skip: _skip, (tester) async {
      await sized(tester, const Size(800, 700));
      await tester.pumpWidget(
        app(dark, const Scaffold(body: Center(child: LinewildWelcome()))),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/welcome_$mode.png'),
      );
    });
  }
}
