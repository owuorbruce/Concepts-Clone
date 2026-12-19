part of 'page.dart';

enum GallerySort { edited, created, name }

/// The home gallery: a "New drawing" tile, then the drawings of the current
/// folder as large thumbnails (newest first), with folders as stacked tiles.
/// Long-press (or right-click) a drawing to rename, duplicate, move or
/// delete it; deleting moves it to Recently deleted.
class DrawingGallery extends StatefulWidget {
  const DrawingGallery({
    super.key,
    this.remote,
    this.side,
    this.header,
    this.footer,
    this.menuItems = const [],
  });

  final ExternalStorage? remote;

  /// Shown to the right of the grid on wide screens (quick start).
  final Widget? side;

  /// Shown above the grid (the update banner).
  final Widget? header;

  /// Shown below the grid: the full file browser, so its tools (import,
  /// folders, storage connections) stay one tap away as before.
  final Widget? footer;

  /// Extra entries for the "…" menu (templates, folders, settings).
  final List<LwMenuItem> menuItems;

  @override
  State<DrawingGallery> createState() => DrawingGalleryState();
}

class _GalleryData {
  const _GalleryData(this.folders, this.files);

  final List<FileSystemDirectory<NoteFile>> folders;
  final List<FileSystemFile<NoteFile>> files;
}

class DrawingGalleryState extends State<DrawingGallery> {
  late DocumentFileSystem _fileSystem;
  String _folder = '';
  String _query = '';
  GallerySort _sort = GallerySort.edited;
  late Future<_GalleryData> _data;

  bool get _isLocal => widget.remote == null;

  @override
  void initState() {
    super.initState();
    _fileSystem = context.read<ButterflyFileSystem>().buildDocumentSystem(
      widget.remote,
    );
    _data = _load();
  }

  @override
  void didUpdateWidget(covariant DrawingGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.remote != widget.remote) {
      _fileSystem = context.read<ButterflyFileSystem>().buildDocumentSystem(
        widget.remote,
      );
      _folder = '';
      reload();
    }
  }

  void reload() => setState(() => _data = _load());

  Future<_GalleryData> _load() async {
    final searching = _query.isNotEmpty;
    final entity = await _fileSystem.getAsset(
      searching ? '' : _folder,
      listLevel: searching ? allListLevel : 2,
    );
    final folders = <FileSystemDirectory<NoteFile>>[];
    final files = <FileSystemFile<NoteFile>>[];
    void collect(FileSystemEntity<NoteFile> asset, bool deep) {
      if (isInRecentlyDeleted(asset.location)) return;
      if (asset is FileSystemFile<NoteFile>) {
        if (!searching ||
            asset.fileNameWithoutExtension.toLowerCase().contains(
              _query.toLowerCase(),
            )) {
          files.add(asset);
        }
      } else if (asset is FileSystemDirectory<NoteFile>) {
        if (deep) {
          for (final child in asset.assets) {
            collect(child, true);
          }
        } else {
          folders.add(asset);
        }
      }
    }

    if (entity is FileSystemDirectory<NoteFile>) {
      for (final asset in entity.assets) {
        collect(asset, searching);
      }
    }
    int byDate(DateTime? a, DateTime? b) =>
        (b ?? DateTime(0)).compareTo(a ?? DateTime(0));
    files.sort(
      (a, b) => switch (_sort) {
        GallerySort.edited => byDate(a.lastModified, b.lastModified),
        GallerySort.created => byDate(a.creationTime, b.creationTime),
        GallerySort.name => a.fileName.toLowerCase().compareTo(
          b.fileName.toLowerCase(),
        ),
      },
    );
    folders.sort(
      (a, b) => a.fileName.toLowerCase().compareTo(b.fileName.toLowerCase()),
    );
    return _GalleryData(folders, files);
  }

  void _newDrawing() {
    GoRouter.of(context).pushNamed(
      'new',
      queryParameters: {
        if (_folder.isNotEmpty) 'directory': _folder,
        if (widget.remote != null) 'remote': widget.remote!.identifier,
      },
    );
  }

  Future<void> _open(FileSystemFile<NoteFile> file) async {
    await openFile(context, false, file.location);
    if (mounted) reload();
  }

  Future<void> _rename(FileSystemFile<NoteFile> file) async {
    final loc = AppLocalizations.of(context);
    final controller = TextEditingController(
      text: file.fileNameWithoutExtension,
    );
    final name = await showLwDialog<String>(
      context: context,
      builder: (context) => LwDialog(
        title: loc.rename,
        content: TextField(
          controller: controller,
          autofocus: true,
          onSubmitted: (value) => Navigator.of(context).pop(value),
        ),
        actions: [
          LwButton.quiet(
            label: MaterialLocalizations.of(context).cancelButtonLabel,
            onPressed: () => Navigator.of(context).pop(),
          ),
          LwButton.primary(
            label: loc.rename,
            onPressed: () => Navigator.of(context).pop(controller.text),
          ),
        ],
      ),
    );
    controller.dispose();
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty || trimmed == file.fileNameWithoutExtension) return;
    final extension = file.fileExtension.isEmpty
        ? ''
        : '.${file.fileExtension}';
    final renamed = await _fileSystem.renameAsset(
      file.path,
      '$trimmed$extension',
    );
    if (renamed != null && mounted) {
      await context.read<SettingsCubit>().moveAssetReferences(
        file.location,
        renamed.location,
      );
    }
    if (mounted) reload();
  }

  Future<void> _duplicate(FileSystemFile<NoteFile> file) async {
    final target = await _fileSystem.findAvailableName(file.path);
    await _fileSystem.duplicateAsset(file.path, target);
    if (mounted) reload();
  }

  Future<void> _move(FileSystemFile<NoteFile> file) async {
    await showDialog<void>(
      context: context,
      builder: (context) => FileSystemAssetMoveDialog(
        assets: [file.location],
        fileSystem: _fileSystem,
      ),
    );
    if (mounted) reload();
  }

  Future<void> _delete(FileSystemFile<NoteFile> file) async {
    final loc = AppLocalizations.of(context);
    final settings = context.read<SettingsCubit>();
    if (!_isLocal) {
      // Remote storage has no Recently deleted: confirm, then delete.
      final ok = await showLwDialog<bool>(
        context: context,
        builder: (context) => LwDialog(
          title: loc.delete,
          content: Text(loc.areYouSure),
          actions: [
            LwButton.quiet(
              label: MaterialLocalizations.of(context).cancelButtonLabel,
              onPressed: () => Navigator.of(context).pop(false),
            ),
            LwButton.primary(
              label: loc.delete,
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      );
      if (ok != true) return;
      await _fileSystem.deleteAsset(file.path);
      await settings.removeRecentHistory(file.location);
      if (mounted) reload();
      return;
    }
    final store = RecentlyDeletedStore(DocumentTrashBackend(_fileSystem));
    final entry = await store.trash(file.path);
    await settings.removeRecentHistory(file.location);
    if (!mounted) return;
    reload();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(loc.linewildMovedToRecentlyDeleted),
        action: SnackBarAction(
          label: loc.linewildUndo,
          onPressed: () async {
            await store.restore(entry);
            if (mounted) reload();
          },
        ),
      ),
    );
  }

  String _date(BuildContext context, DateTime? date) {
    if (date == null) return '';
    final loc = AppLocalizations.of(context);
    final now = DateTime.now();
    final day = DateTime(date.year, date.month, date.day);
    final today = DateTime(now.year, now.month, now.day);
    final days = today.difference(day).inDays;
    if (days == 0) return loc.linewildEditedToday;
    if (days == 1) return loc.linewildEditedYesterday;
    return DateFormat.MMMd(Localizations.localeOf(context).toLanguageTag())
        .format(date);
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final palette = LwPalette.of(context);
    final textTheme = Theme.of(context).textTheme;
    final folderName = _folder.split('/').where((e) => e.isNotEmpty).lastOrNull;
    final title = Row(
      children: [
        if (_folder.isNotEmpty) ...[
          LwIconButton(
            tooltip: loc.linewildBack,
            icon: const PhosphorIcon(PhosphorIconsLight.caretLeft),
            onPressed: () {
              final parts = _folder.split('/')..removeLast();
              _folder = parts.join('/');
              reload();
            },
          ),
          const SizedBox(width: LwSpace.xs),
        ],
        Expanded(
          child: Text(
            folderName ?? loc.linewildAllDrawings,
            style: textTheme.headlineMedium,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
    final controls = Wrap(
      spacing: LwSpace.m,
      runSpacing: LwSpace.s,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: LwTextField(
            key: const ValueKey('linewild-gallery-search'),
            search: true,
            hint: loc.linewildSearchDrawings,
            onChanged: (value) {
              _query = value.trim();
              reload();
            },
          ),
        ),
        LwMenu(
          items: [
            for (final sort in GallerySort.values)
              LwMenuItem(
                label: switch (sort) {
                  GallerySort.edited => loc.linewildSortEdited,
                  GallerySort.created => loc.linewildSortCreated,
                  GallerySort.name => loc.linewildSortName,
                },
                icon: _sort == sort
                    ? PhosphorIcon(
                        PhosphorIconsLight.check,
                        color: palette.accent,
                      )
                    : const SizedBox(width: 24),
                onPressed: () {
                  _sort = sort;
                  reload();
                },
              ),
          ],
          builder: (context, controller) => OutlinedButton.icon(
            key: const ValueKey('linewild-gallery-sort'),
            onPressed: controller.open,
            icon: const PhosphorIcon(PhosphorIconsLight.sortDescending),
            label: Text(switch (_sort) {
              GallerySort.edited => loc.linewildSortEdited,
              GallerySort.created => loc.linewildSortCreated,
              GallerySort.name => loc.linewildSortName,
            }),
          ),
        ),
        if (widget.menuItems.isNotEmpty)
          LwMenu(
            items: widget.menuItems,
            builder: (context, controller) => LwIconButton(
              key: const ValueKey('linewild-gallery-more'),
              tooltip: loc.more,
              icon: const PhosphorIcon(PhosphorIconsLight.dotsThree),
              onPressed: controller.open,
            ),
          ),
      ],
    );
    final grid = FutureBuilder<_GalleryData>(
      future: _data,
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data == null) {
          if (snapshot.hasError) {
            return Text('${snapshot.error}');
          }
          return const Padding(
            padding: EdgeInsets.all(LwSpace.xxl),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final tiles = <Widget>[
          if (_query.isEmpty)
            _NewDrawingTile(label: loc.linewildNewDrawing, onTap: _newDrawing),
          if (_query.isEmpty)
            for (final folder in data.folders)
              _FolderTile(
                key: ValueKey(('linewild-gallery-folder', folder.path)),
                folder: folder,
                onTap: () {
                  _folder = folder.path;
                  reload();
                },
              ),
          for (final file in data.files)
            _DrawingTile(
              key: ValueKey(('linewild-gallery-drawing', file.path)),
              file: file,
              subtitle: _date(context, file.lastModified),
              onOpen: () => _open(file),
              items: [
                LwMenuItem(
                  label: loc.rename,
                  icon: const PhosphorIcon(PhosphorIconsLight.textT),
                  onPressed: () => _rename(file),
                ),
                LwMenuItem(
                  label: loc.duplicate,
                  icon: const PhosphorIcon(PhosphorIconsLight.copy),
                  onPressed: () => _duplicate(file),
                ),
                LwMenuItem(
                  label: loc.linewildMoveToFolder,
                  icon: const PhosphorIcon(PhosphorIconsLight.folderSimple),
                  onPressed: () => _move(file),
                ),
                LwMenuItem(
                  label: loc.delete,
                  icon: const PhosphorIcon(PhosphorIconsLight.trash),
                  danger: true,
                  onPressed: () => _delete(file),
                ),
              ],
            ),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GridView.extent(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              maxCrossAxisExtent: 240,
              mainAxisSpacing: LwSpace.xl + 4,
              crossAxisSpacing: LwSpace.xl,
              childAspectRatio: 220 / 214,
              children: tiles,
            ),
            if (data.files.isEmpty && data.folders.isEmpty)
              Padding(
                padding: const EdgeInsets.all(LwSpace.xl),
                child: Text(
                  loc.linewildNoDrawings,
                  style: textTheme.bodyMedium?.copyWith(
                    color: palette.textSecondary,
                  ),
                ),
              ),
          ],
        );
      },
    );
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?widget.header,
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 640) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  title,
                  const SizedBox(height: LwSpace.m),
                  controls,
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: title),
                controls,
              ],
            );
          },
        ),
        const SizedBox(height: LwSpace.xl),
        grid,
      ],
    );
    final footer = widget.footer;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(
        horizontal: LwSpace.xl,
        vertical: LwSpace.xl + 4,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final side = widget.side;
          final narrow = constraints.maxWidth < 900;
          if (side == null || narrow) {
            // Narrow: quick start between the drawings and the files.
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                main,
                if (side != null) ...[const SizedBox(height: LwSpace.xl), side],
                if (footer != null) ...[
                  const SizedBox(height: LwSpace.xxl),
                  footer,
                ],
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    main,
                    if (footer != null) ...[
                      const SizedBox(height: LwSpace.xxl),
                      footer,
                    ],
                  ],
                ),
              ),
              const SizedBox(width: LwSpace.xl),
              SizedBox(width: 350, child: side),
            ],
          );
        },
      ),
    );
  }
}

class _NewDrawingTile extends StatelessWidget {
  const _NewDrawingTile({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = LwPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Material(
            key: const ValueKey('linewild-gallery-new'),
            color: palette.accent.withValues(alpha: 0.05),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(LwRadii.card),
              side: BorderSide(
                color: palette.accent.withValues(alpha: 0.5),
                width: 1.5,
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(LwRadii.card),
              onTap: onTap,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  PhosphorIcon(
                    PhosphorIconsLight.plus,
                    size: 30,
                    color: palette.accent,
                  ),
                  const SizedBox(height: LwSpace.s + 2),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: palette.text,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The thumbnail of a drawing on a white page, or a page icon without one.
class _Thumbnail extends StatelessWidget {
  const _Thumbnail({this.bytes});

  final Uint8List? bytes;

  @override
  Widget build(BuildContext context) {
    final palette = LwPalette.of(context);
    final image = bytes;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(LwRadii.card),
        border: Border.all(color: palette.hairline),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(LwRadii.card),
        child: image == null || image.isEmpty
            ? Center(
                child: PhosphorIcon(
                  PhosphorIconsLight.scribbleLoop,
                  size: 36,
                  color: palette.textDisabled,
                ),
              )
            : Image.memory(
                image,
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                gaplessPlayback: true,
                errorBuilder: (context, _, _) => const SizedBox.shrink(),
              ),
      ),
    );
  }
}

Uint8List? _thumbnailOf(FileSystemFile<NoteFile> file) {
  try {
    final data = file.data;
    if (data == null) return null;
    final bytes = displayConnectionNoteFile(null, data)?.getThumbnail();
    return bytes == null || bytes.isEmpty ? null : bytes;
  } catch (_) {
    return null;
  }
}

class _DrawingTile extends StatelessWidget {
  const _DrawingTile({
    super.key,
    required this.file,
    required this.subtitle,
    required this.onOpen,
    required this.items,
  });

  final FileSystemFile<NoteFile> file;
  final String subtitle;
  final VoidCallback onOpen;
  final List<LwMenuItem> items;

  @override
  Widget build(BuildContext context) {
    final palette = LwPalette.of(context);
    return LwMenu(
      items: items,
      builder: (context, controller) => Semantics(
        button: true,
        label: file.fileNameWithoutExtension,
        hint: AppLocalizations.of(context).linewildDrawingOptions,
        child: InkWell(
          borderRadius: BorderRadius.circular(LwRadii.card),
          onTap: onOpen,
          onLongPress: controller.open,
          onSecondaryTap: controller.open,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _Thumbnail(bytes: _thumbnailOf(file))),
              const SizedBox(height: LwSpace.s + 2),
              Text(
                file.fileNameWithoutExtension,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: palette.text,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                style: TextStyle(fontSize: 13, color: palette.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FolderTile extends StatelessWidget {
  const _FolderTile({super.key, required this.folder, required this.onTap});

  final FileSystemDirectory<NoteFile> folder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = LwPalette.of(context);
    final thumbnails = folder.assets
        .whereType<FileSystemFile<NoteFile>>()
        .take(3)
        .map(_thumbnailOf)
        .toList();
    return InkWell(
      borderRadius: BorderRadius.circular(LwRadii.card),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              children: [
                // A stack of up to three thumbnails behind each other.
                for (var i = 2; i >= 0; i--)
                  Positioned.fill(
                    left: i * 8.0,
                    top: (2 - i) * 6.0,
                    right: (2 - i) * 8.0,
                    bottom: i * 6.0,
                    child: Opacity(
                      opacity: 1 - i * 0.25,
                      child: _Thumbnail(
                        bytes: i < thumbnails.length ? thumbnails[i] : null,
                      ),
                    ),
                  ),
                Positioned(
                  left: LwSpace.s,
                  bottom: LwSpace.s,
                  child: PhosphorIcon(
                    PhosphorIconsFill.folderSimple,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: LwSpace.s + 2),
          Text(
            folder.fileName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: palette.text,
            ),
          ),
          Text(
            '${folder.assets.length}',
            style: TextStyle(fontSize: 13, color: palette.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// Drawings deleted from the gallery, kept for 30 days.
class RecentlyDeletedView extends StatefulWidget {
  const RecentlyDeletedView({super.key});

  @override
  State<RecentlyDeletedView> createState() => _RecentlyDeletedViewState();
}

class _RecentlyDeletedViewState extends State<RecentlyDeletedView> {
  late final RecentlyDeletedStore _store;
  late Future<List<DeletedDrawing>> _entries;

  @override
  void initState() {
    super.initState();
    _store = RecentlyDeletedStore(
      DocumentTrashBackend(
        context.read<ButterflyFileSystem>().buildDocumentSystem(null),
      ),
    );
    _entries = _store.entries();
  }

  void _reload() => setState(() => _entries = _store.entries());

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final palette = LwPalette.of(context);
    final textTheme = Theme.of(context).textTheme;
    return FutureBuilder<List<DeletedDrawing>>(
      future: _entries,
      builder: (context, snapshot) {
        final entries = snapshot.data ?? const <DeletedDrawing>[];
        return ListView(
          padding: const EdgeInsets.symmetric(
            horizontal: LwSpace.xl,
            vertical: LwSpace.xl + 4,
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    loc.linewildRecentlyDeleted,
                    style: textTheme.headlineMedium,
                  ),
                ),
                if (entries.isNotEmpty)
                  LwButton(
                    key: const ValueKey('linewild-empty-trash'),
                    label: loc.linewildEmptyRecentlyDeleted,
                    onPressed: () async {
                      await _store.empty();
                      _reload();
                    },
                  ),
              ],
            ),
            const SizedBox(height: LwSpace.s),
            Text(
              loc.linewildRecentlyDeletedHint,
              style: textTheme.bodyMedium?.copyWith(
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: LwSpace.l),
            if (snapshot.hasData && entries.isEmpty)
              Text(
                loc.linewildNothingDeleted,
                style: textTheme.bodyMedium?.copyWith(
                  color: palette.textSecondary,
                ),
              ),
            for (final entry in entries)
              ListTile(
                key: ValueKey(('linewild-deleted', entry.trashPath)),
                leading: const PhosphorIcon(PhosphorIconsLight.file),
                title: Text(entry.name),
                subtitle: Text(
                  '${entry.originalPath} · ${DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag()).format(entry.deletedAt)}',
                ),
                trailing: Wrap(
                  spacing: LwSpace.s,
                  children: [
                    LwButton(
                      label: loc.linewildRestore,
                      onPressed: () async {
                        await _store.restore(entry);
                        _reload();
                      },
                    ),
                    LwButton.quiet(
                      label: loc.linewildDeleteForever,
                      onPressed: () async {
                        await _store.deleteForever(entry);
                        _reload();
                      },
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
