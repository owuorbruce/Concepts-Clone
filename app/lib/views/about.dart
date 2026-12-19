import 'package:butterfly/api/links.dart';
import 'package:butterfly/main.dart';
import 'package:butterfly/src/generated/i18n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// The About entry: the Linewild icon, the credit to Butterfly and both
/// project links.
class LinewildAboutTile extends StatelessWidget {
  const LinewildAboutTile({super.key});

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: .start,
        children: [
          Row(
            children: [
              Image.asset(logoFullAsset, width: 72, height: 72),
              const SizedBox(width: 16),
              Expanded(child: Text(loc.linewildCredit)),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              TextButton(
                onPressed: () =>
                    launchUrl(kLinewildRepoUri, mode: .externalApplication),
                child: Text(loc.linewildRepository),
              ),
              TextButton(
                onPressed: () =>
                    launchUrl(kButterflyRepoUri, mode: .externalApplication),
                child: Text(loc.butterflyRepository),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
