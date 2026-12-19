import 'package:butterfly/actions/new.dart';
import 'package:butterfly/actions/settings.dart';
import 'package:butterfly/api/file_system.dart';
import 'package:butterfly/api/open.dart';
import 'package:butterfly/cubits/settings.dart';
import 'package:butterfly/dialogs/template.dart';
import 'package:butterfly/models/defaults.dart';
import 'package:butterfly/settings/home.dart';
import 'package:butterfly/views/files/card.dart';

import 'dart:typed_data';

import 'package:butterfly/views/files/recent.dart';
import 'package:butterfly/dialogs/file_system/move.dart';
import 'package:butterfly/services/recently_deleted.dart';
import 'package:butterfly/theme/components/components.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:butterfly_api/butterfly_api.dart';
import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:butterfly/src/generated/i18n/app_localizations.dart';
import 'package:lw_file_system/lw_file_system.dart';
import 'package:material_leap/material_leap.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../main.dart';
import '../files/view.dart';

part 'start.dart';
part 'header.dart';
part 'gallery.dart';
part 'sidebar.dart';

class HomePage extends StatefulWidget {
  final AssetLocation? selectedAsset;

  const HomePage({super.key, this.selectedAsset});

  @override
  State<HomePage> createState() => _HomePageState();
}

enum _MobileTab { home, files, settings }

enum _HomeSection { drawings, folders, templates, deleted }

class _HomePageState extends State<HomePage> {
  final GlobalKey<FilesViewState> _filesViewKey = GlobalKey();
  final GlobalKey<DrawingGalleryState> _galleryKey = GlobalKey();
  ExternalStorage? _remote;
  _MobileTab _tab = _MobileTab.home;
  _HomeSection _section = _HomeSection.drawings;

  /// Recently deleted is purged once per app start.
  static bool _purged = false;

  @override
  void initState() {
    super.initState();
    _remote = context.read<SettingsCubit>().state.getDefaultRemote();
    if (!_purged) {
      _purged = true;
      final documents = context.read<ButterflyFileSystem>().buildDocumentSystem(
        null,
      );
      RecentlyDeletedStore(DocumentTrashBackend(documents))
          .purgeExpired()
          .catchError((_) => 0);
    }
  }

  void _reloadAll() {
    setState(() {
      _filesViewKey.currentState?.reloadFileSystem();
      _galleryKey.currentState?.reload();
    });
  }

  void _pushSection(BuildContext context, _HomeSection section) {
    final quickstart = _QuickstartHomeView(
      remote: _remote,
      isMobile: true,
      onReload: _reloadAll,
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(),
          body: switch (section) {
            _HomeSection.templates => ListView(children: [quickstart]),
            _ => const RecentlyDeletedView(),
          },
        ),
      ),
    );
  }

  void updateRemote(ExternalStorage? remote) {
    setState(() {
      _remote = remote;
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isMobile = size.shortestSide < LeapBreakpoints.compact;
    final isMobileLandscape = isMobile && size.width > size.height;
    final isDesktop = !isMobile && size.width > LeapBreakpoints.expanded;
    return BlocBuilder<SettingsCubit, ButterflySettings>(
      buildWhen: (previous, current) =>
          previous.bannerVisibility != current.bannerVisibility ||
          previous.lastVersion != current.lastVersion,
      builder: (context, settings) {
        return FutureBuilder<bool>(
          future: context.read<SettingsCubit>().hasNewerVersion(),
          builder: (context, snapshot) {
            final hasNewerVersion = snapshot.data ?? false;
            final showBanner =
                settings.bannerVisibility == .always ||
                (settings.bannerVisibility == .onlyOnUpdates &&
                    hasNewerVersion);
            final appBar = WindowTitleBar<SettingsCubit, ButterflySettings>(
              title: isMobile || !showBanner
                  ? Column(
                      crossAxisAlignment: .start,
                      children: [
                        Text(shortApplicationName),
                        Text(
                          applicationVersionName,
                          style: TextTheme.of(context).labelMedium,
                        ),
                      ],
                    )
                  : const LwWordmark(size: 18),
              onlyShowOnDesktop: showBanner && isDesktop,
              actions: [
                if (isMobile || !showBanner) ...[
                  if (isMobile)
                    IconButton(
                      icon: const PhosphorIcon(PhosphorIconsLight.shootingStar),
                      selectedIcon: const PhosphorIcon(
                        PhosphorIconsFill.shootingStar,
                      ),
                      tooltip: AppLocalizations.of(context).whatsNew,
                      isSelected: hasNewerVersion,
                      onPressed: () {
                        openReleaseNotes();
                        context.read<SettingsCubit>().updateLastVersion();
                      },
                    ),
                  IconButton(
                    icon: const PhosphorIcon(PhosphorIconsLight.bookOpen),
                    tooltip: AppLocalizations.of(context).documentation,
                    onPressed: () => openHelp(['intro']),
                  ),
                  if (!isMobile)
                    IconButton(
                      icon: const PhosphorIcon(PhosphorIconsLight.gear),
                      tooltip: AppLocalizations.of(context).settings,
                      onPressed: () => openSettings(context),
                    ),
                  if (!isMobile) _getBannerVisibilityWidget(context, settings),
                ],
              ],
            );
            final loc = AppLocalizations.of(context);
            final quickstart = _QuickstartHomeView(
              remote: _remote,
              isMobile: isMobile,
              onReload: _reloadAll,
            );
            final galleryMenu = <LwMenuItem>[
              LwMenuItem(
                label: loc.templates,
                icon: const PhosphorIcon(PhosphorIconsLight.squaresFour),
                onPressed: () => isMobile
                    ? _pushSection(context, _HomeSection.templates)
                    : setState(() => _section = _HomeSection.templates),
              ),
              LwMenuItem(
                label: loc.linewildFolders,
                icon: const PhosphorIcon(PhosphorIconsLight.folder),
                onPressed: () => setState(() {
                  _section = _HomeSection.folders;
                  _tab = _MobileTab.files;
                }),
              ),
              LwMenuItem(
                label: loc.linewildRecentlyDeleted,
                icon: const PhosphorIcon(PhosphorIconsLight.trash),
                onPressed: () => isMobile
                    ? _pushSection(context, _HomeSection.deleted)
                    : setState(() => _section = _HomeSection.deleted),
              ),
            ];
            final filesView = FilesView(
              activeAsset: widget.selectedAsset,
              remote: _remote,
              isMobile: isMobile,
              isPage: isMobile,
              key: _filesViewKey,
              onRemoteChanged: (value) => updateRemote(value),
            );
            final gallery = DrawingGallery(
              key: _galleryKey,
              remote: _remote,
              header: !isMobile
                  ? _HeaderHomeView(
                      hasNewerVersion: hasNewerVersion,
                      isDesktop: isDesktop,
                      showBanner: showBanner,
                    )
                  : null,
              side: isMobile
                  ? Column(
                      crossAxisAlignment: .stretch,
                      children: [
                        quickstart,
                        RecentFilesView(replace: false, asGrid: true),
                      ],
                    )
                  // Desktop: templates and the file browser (import, new
                  // folder, storage) beside the drawings, without scrolling
                  // past them.
                  : Column(
                      crossAxisAlignment: .stretch,
                      children: [
                        quickstart,
                        const SizedBox(height: LwSpace.xl),
                        filesView,
                      ],
                    ),
              menuItems: galleryMenu,
            );
            if (!isMobile) {
              final section = switch (_section) {
                _HomeSection.drawings => gallery,
                _HomeSection.folders => SingleChildScrollView(
                  padding: const EdgeInsets.all(LwSpace.l),
                  child: filesView,
                ),
                _HomeSection.templates => SingleChildScrollView(
                  padding: const EdgeInsets.all(LwSpace.xl),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: quickstart,
                    ),
                  ),
                ),
                _HomeSection.deleted => const RecentlyDeletedView(),
              };
              return Scaffold(
                appBar: appBar,
                body: Row(
                  children: [
                    _HomeSidebar(
                      section: _section,
                      onSelect: (section) => setState(() => _section = section),
                    ),
                    Expanded(child: section),
                  ],
                ),
              );
            }
            final destinations = [
              (PhosphorIconsLight.house, PhosphorIconsFill.house, loc.home),
              (PhosphorIconsLight.folder, PhosphorIconsFill.folder, loc.files),
              (PhosphorIconsLight.gear, PhosphorIconsFill.gear, loc.settings),
            ];
            return Scaffold(
              bottomNavigationBar: !isMobileLandscape
                  ? NavigationBar(
                      destinations: [
                        for (final (icon, selected, label) in destinations)
                          NavigationDestination(
                            icon: Icon(icon, textDirection: .ltr),
                            selectedIcon: Icon(selected, textDirection: .ltr),
                            label: label,
                          ),
                      ],
                      onDestinationSelected: (index) {
                        setState(() {
                          _tab = _MobileTab.values[index];
                        });
                      },
                      selectedIndex: _tab.index,
                    )
                  : null,
              body: Row(
                children: [
                  if (isMobileLandscape) ...[
                    NavigationRail(
                      destinations: [
                        for (final (icon, selected, label) in destinations)
                          NavigationRailDestination(
                            icon: Icon(icon, textDirection: .ltr),
                            selectedIcon: Icon(selected, textDirection: .ltr),
                            label: Text(label),
                          ),
                      ],
                      onDestinationSelected: (index) {
                        setState(() {
                          _tab = _MobileTab.values[index];
                        });
                      },
                      selectedIndex: _tab.index,
                      labelType: NavigationRailLabelType.selected,
                    ),
                    const VerticalDivider(width: 1),
                  ],
                  Expanded(
                    child: DefaultTabController(
                      length: 1,
                      child: switch (_tab) {
                        _MobileTab.home => Scaffold(
                          appBar: appBar,
                          body: gallery,
                        ),
                        _MobileTab.files => filesView,
                        _MobileTab.settings => SettingsPage(),
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
