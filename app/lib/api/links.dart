/// Public links for Linewild. Every link a user can open from the app points
/// at the Linewild repository, never at upstream Butterfly downloads.
library;

const kLinewildRepo = 'https://github.com/owuorbruce/Concepts-Clone';
const kButterflyRepo = 'https://github.com/LinwoodDev/Butterfly';

final kLinewildRepoUri = Uri.parse(kLinewildRepo);
final kLinewildReadmeUri = Uri.parse('$kLinewildRepo#readme');
final kLinewildReleasesUri = Uri.parse('$kLinewildRepo/releases');
final kLinewildIssuesUri = Uri.parse('$kLinewildRepo/issues');
final kLinewildLicenseUri = Uri.parse('$kLinewildRepo/blob/main/LICENSE');
final kLinewildPrivacyUri = Uri.parse(
  '$kLinewildRepo/blob/feature/amaze-editor-shell/docs/privacy.md',
);
final kLinewildLatestReleaseApi = Uri.parse(
  'https://api.github.com/repos/owuorbruce/Concepts-Clone/releases/latest',
);
final kButterflyRepoUri = Uri.parse(kButterflyRepo);

/// README sections ("## Help" in README.md) for the help buttons, by the
/// first part of the help location the app asks for.
const _helpSections = {
  'intro': 'getting-started',
  'migrating': 'getting-started',
  'tools': 'tools',
  'utilities': 'tools',
  'pages': 'pages-layers-areas-and-waypoints',
  'layers': 'pages-layers-areas-and-waypoints',
  'areas': 'pages-layers-areas-and-waypoints',
  'waypoints': 'pages-layers-areas-and-waypoints',
  'storage': 'files-and-storage',
  'add': 'import-and-export',
  'exporting': 'import-and-export',
  'templates': 'templates-backgrounds-and-packs',
  'background': 'templates-backgrounds-and-packs',
  'pack': 'templates-backgrounds-and-packs',
  'shortcuts': 'keyboard-shortcuts',
  'collaboration': 'collaboration',
};

/// The README section a help button opens; the Help section when no
/// section matches [pageLocation].
Uri linewildHelpUri(List<String> pageLocation) {
  final section = pageLocation.isEmpty
      ? null
      : _helpSections[pageLocation.first];
  return Uri.parse('$kLinewildRepo#${section ?? 'help'}');
}
