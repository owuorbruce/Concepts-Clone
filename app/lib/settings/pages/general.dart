part of '../home.dart';

final _generalSettingsPage = SettingsLeapPage<ButterflySettings>(
  displayName: (context) => AppLocalizations.of(context).general,
  icon: PhosphorIconsLight.gear,
  appBarBuilder: _butterflyAppBar,
  sections: {
    'update': SettingsLeapSection(
      displayName: (context) => AppLocalizations.of(context).update,
      settings: [
        SettingsLeapCustomSetting(
          displayName: (context) => AppLocalizations.of(context).currentVersion,
          builder: _currentVersionSetting,
        ),
        SettingsLeapCustomSetting(
          displayName: (context) =>
              AppLocalizations.of(context).checkForUpdates,
          enabled: (context, state) => !kIsWeb,
          builder: (context, state) => const _UpdateCheckSetting(),
        ),
      ],
    ),
    'community': SettingsLeapSection(
      settings: [
        SettingsLeapActionSetting(
          displayName: (context) => AppLocalizations.of(context).documentation,
          icon: PhosphorIconsLight.article,
          onTap: (context) => _openUrl(linewildHelpUri(const [])),
        ),
        SettingsLeapActionSetting(
          displayName: (context) => AppLocalizations.of(context).releaseNotes,
          icon: PhosphorIconsLight.flag,
          onTap: (context) => openReleaseNotes(),
        ),
        SettingsLeapActionSetting(
          displayName: (context) => AppLocalizations.of(context).sourceCode,
          icon: PhosphorIconsLight.code,
          onTap: (context) => _openUrl(kLinewildRepoUri),
        ),
        SettingsLeapActionSetting(
          displayName: (context) => AppLocalizations.of(context).report,
          icon: PhosphorIconsLight.bug,
          onTap: (context) => _openUrl(kLinewildIssuesUri),
        ),
      ],
    ),
    'legal': SettingsLeapSection(
      settings: [
        SettingsLeapCustomSetting(
          displayName: (context) => AppLocalizations.of(context).linewildCredit,
          builder: (context, state) => const LinewildAboutTile(),
        ),
        SettingsLeapActionSetting(
          displayName: (context) => AppLocalizations.of(context).license,
          icon: PhosphorIconsLight.stack,
          onTap: (context) => _openUrl(kLinewildLicenseUri),
        ),
        SettingsLeapActionSetting(
          displayName: (context) => AppLocalizations.of(context).privacypolicy,
          icon: PhosphorIconsLight.shield,
          onTap: (context) => _openUrl(kLinewildPrivacyUri),
        ),
        SettingsLeapActionSetting(
          displayName: (context) =>
              AppLocalizations.of(context).thirdPartyLicenses,
          icon: PhosphorIconsLight.file,
          onTap: (context) => showLicensePage(
            context: context,
            applicationName: applicationName,
            applicationLegalese: AppLocalizations.of(context).linewildCredit,
          ),
        ),
      ],
    ),
  },
);

class _Meta {
  const _Meta({
    required this.stableVersion,
    required this.nightlyVersion,
    required this.developVersion,
    required this.mainVersion,
  });

  /// Reads GitHub's "latest release" answer. Linewild publishes stable
  /// builds only, so nightly, develop and main mirror the stable tag.
  factory _Meta.fromGitHub(Map<String, dynamic> json) {
    var tag = json['tag_name']?.toString() ?? '?';
    if (tag.startsWith('v')) tag = tag.substring(1);
    return _Meta(
      stableVersion: tag,
      nightlyVersion: tag,
      developVersion: tag,
      mainVersion: tag,
    );
  }

  final String stableVersion;
  final String nightlyVersion;
  final String developVersion;
  final String mainVersion;
}

Widget _currentVersionSetting(BuildContext context, ButterflySettings state) {
  return FutureBuilder<String>(
    future: getCurrentVersion(),
    builder: (context, snapshot) {
      final currentVersion = snapshot.data ?? '?';
      final currentVersionName = '$applicationVersionName $currentVersion'
          .trim();
      return ListTile(
        title: Text(AppLocalizations.of(context).currentVersion),
        subtitle: Text(currentVersionName),
        onTap: () => saveToClipboard(context, currentVersion),
      );
    },
  );
}

class _UpdateCheckSetting extends StatefulWidget {
  const _UpdateCheckSetting();

  @override
  State<_UpdateCheckSetting> createState() => _UpdateCheckSettingState();
}

class _UpdateCheckSettingState extends State<_UpdateCheckSetting> {
  Future<_Meta>? _metaFuture;
  final Future<String> _currentVersion = getCurrentVersion();

  void _loadMeta() {
    setState(() {
      _metaFuture = _fetchMeta();
    });
  }

  Future<_Meta> _fetchMeta() async {
    final response = await http.get(kLinewildLatestReleaseApi);
    if (response.statusCode == 404) {
      // No release published yet.
      return const _Meta(
        stableVersion: '?',
        nightlyVersion: '?',
        developVersion: '?',
        mainVersion: '?',
      );
    }
    return _Meta.fromGitHub({...json.decode(response.body)});
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _currentVersion,
      builder: (context, snapshot) {
        final currentVersion = snapshot.data ?? '?';
        return FutureBuilder<_Meta>(
          future: _metaFuture,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return ListTile(
                title: Text(AppLocalizations.of(context).error),
                subtitle: Text('${snapshot.error}'),
              );
            }
            if (snapshot.connectionState == .waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (!snapshot.hasData) {
              return ListTile(
                title: Text(AppLocalizations.of(context).checkForUpdates),
                subtitle: Text(
                  AppLocalizations.of(context).checkForUpdatesWarning,
                ),
                onTap: _loadMeta,
              );
            }

            final meta = snapshot.data!;
            final stableVersion = meta.stableVersion;
            final nightlyVersion = meta.nightlyVersion;
            final isStable = currentVersion == stableVersion;
            final isNightly = currentVersion == nightlyVersion;
            final isDevelop = currentVersion == meta.developVersion;
            final isMain = currentVersion == meta.mainVersion;
            final isError =
                meta.nightlyVersion == '?' || meta.stableVersion == '?';
            final isUpdateAvailable =
                !isError && !isStable && !isNightly && !isDevelop && !isMain;

            return Column(
              children: [
                ListTile(
                  title: Text(AppLocalizations.of(context).stable),
                  subtitle: Text(stableVersion),
                  onTap: () => saveToClipboard(context, stableVersion),
                ),
                ListTile(
                  title: Text(AppLocalizations.of(context).nightly),
                  subtitle: Text(nightlyVersion),
                  onTap: () => saveToClipboard(context, nightlyVersion),
                ),
                const Divider(),
                if (isStable)
                  ListTile(
                    title: Text(AppLocalizations.of(context).usingLatestStable),
                  )
                else if (isNightly || isDevelop || isMain)
                  ListTile(
                    title: Text(
                      AppLocalizations.of(context).usingLatestNightly,
                    ),
                  )
                else if (isError)
                  ListTile(title: Text(AppLocalizations.of(context).error))
                else if (isUpdateAvailable)
                  ListTile(
                    title: Text(AppLocalizations.of(context).updateAvailable),
                    subtitle: Text(AppLocalizations.of(context).updateNow),
                    leading: const PhosphorIcon(PhosphorIconsLight.arrowRight),
                    onTap: () => _openUrl(kLinewildReleasesUri),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

Future<void> _openUrl(Uri uri) => launchUrl(uri, mode: .externalApplication);
