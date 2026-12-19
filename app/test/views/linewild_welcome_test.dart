import 'package:butterfly/src/generated/i18n/app_localizations.dart';
import 'package:butterfly/theme.dart';
import 'package:butterfly/views/welcome.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<BuildContext> pump(WidgetTester tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        theme: getThemeData('', true),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    return context;
  }

  final welcome = find.byKey(const ValueKey('linewild-welcome'));

  testWidgets('the welcome shows on first run, three cards, then never '
      'again', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final context = await pump(tester);
    var shown = false;
    maybeShowLinewildWelcome(context).then((value) => shown = value);
    await tester.pumpAndSettle();
    expect(welcome, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('linewild-welcome-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('linewild-welcome-next')));
    await tester.pumpAndSettle();
    expect(find.text('Start drawing'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('linewild-welcome-next')));
    await tester.pumpAndSettle();
    expect(welcome, findsNothing);
    expect(shown, isTrue);

    final again = await tester.runAsync(
      () => maybeShowLinewildWelcome(context),
    );
    await tester.pumpAndSettle();
    expect(again, isFalse);
    expect(welcome, findsNothing);
  });

  test('the welcome opens over home, never over a drawing opened from '
      'outside the app', () {
    expect(welcomeFitsRoute('/'), isTrue);
    expect(welcomeFitsRoute(''), isTrue);
    expect(welcomeFitsRoute('/native'), isFalse);
    expect(welcomeFitsRoute('/local/drawing.bfly'), isFalse);
    expect(welcomeFitsRoute('/remote/server/drawing.bfly'), isFalse);
  });

  testWidgets('skipping also dismisses it for good', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final context = await pump(tester);
    maybeShowLinewildWelcome(context);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('linewild-welcome-skip')));
    await tester.pumpAndSettle();
    expect(welcome, findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(kWelcomeSeenKey), isTrue);
  });

  testWidgets('About → Show welcome shows it again after dismissal', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({kWelcomeSeenKey: true});
    final context = await pump(tester);
    showLinewildWelcome(context);
    await tester.pumpAndSettle();
    expect(welcome, findsOneWidget);
  });
}
