import 'package:butterfly/src/generated/i18n/app_localizations.dart';
import 'package:butterfly/theme/components/components.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Set once the welcome was finished or skipped; it is never shown again by
/// itself after that.
const kWelcomeSeenKey = 'linewild.welcomeSeen';

/// Shows the welcome if it was never dismissed. Returns whether it showed.
/// Whether the first-run welcome may open over the screen at [path]: only
/// over home, never over a drawing opened from outside the app (it then
/// waits for a later start that opens on home).
bool welcomeFitsRoute(String path) => path.isEmpty || path == '/';

Future<bool> maybeShowLinewildWelcome(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(kWelcomeSeenKey) ?? false) return false;
  if (!context.mounted) return false;
  await showLinewildWelcome(context);
  return true;
}

/// Shows the three welcome cards (also from About → Show welcome).
Future<void> showLinewildWelcome(BuildContext context) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => const LinewildWelcome(),
  );
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(kWelcomeSeenKey, true);
}

class LinewildWelcome extends StatefulWidget {
  const LinewildWelcome({super.key});

  @override
  State<LinewildWelcome> createState() => _LinewildWelcomeState();
}

class _LinewildWelcomeState extends State<LinewildWelcome> {
  int _step = 0;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final palette = LwPalette.of(context);
    final textTheme = Theme.of(context).textTheme;
    final cards = [
      (
        PhosphorIconsLight.circleDashed,
        loc.linewildWelcomeWheelTitle,
        loc.linewildWelcomeWheelBody,
      ),
      (
        PhosphorIconsLight.handPointing,
        loc.linewildWelcomeGesturesTitle,
        loc.linewildWelcomeGesturesBody,
      ),
      (
        PhosphorIconsLight.armchair,
        loc.linewildWelcomeObjectsTitle,
        loc.linewildWelcomeObjectsBody,
      ),
    ];
    final (icon, title, body) = cards[_step];
    final last = _step == cards.length - 1;
    return Dialog(
      key: const ValueKey('linewild-welcome'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.all(LwSpace.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const LwWordmark(),
              const SizedBox(height: LwSpace.xl),
              AnimatedSwitcher(
                duration: LwMotion.panel,
                child: Column(
                  key: ValueKey(_step),
                  children: [
                    Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        color: palette.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: palette.hairline),
                      ),
                      child: PhosphorIcon(
                        icon,
                        size: 56,
                        color: palette.accent,
                      ),
                    ),
                    const SizedBox(height: LwSpace.xl),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: textTheme.headlineSmall,
                    ),
                    const SizedBox(height: LwSpace.m),
                    Text(
                      body,
                      textAlign: TextAlign.center,
                      style: textTheme.bodyLarge?.copyWith(
                        color: palette.textSecondary,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: LwSpace.xl),
              Semantics(
                label: loc.linewildWelcomeStep(_step + 1, cards.length),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < cards.length; i++)
                      AnimatedContainer(
                        duration: LwMotion.state,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: i == _step ? 22 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: i == _step ? palette.accent : palette.track,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: LwSpace.xl),
              Row(
                children: [
                  LwButton.quiet(
                    key: const ValueKey('linewild-welcome-skip'),
                    label: loc.linewildSkip,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  LwButton.primary(
                    key: const ValueKey('linewild-welcome-next'),
                    label: last ? loc.linewildStart : loc.linewildNext,
                    onPressed: () => last
                        ? Navigator.of(context).pop()
                        : setState(() => _step++),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
