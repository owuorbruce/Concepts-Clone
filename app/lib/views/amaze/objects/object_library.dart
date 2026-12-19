import 'package:butterfly/api/file_system.dart';
import 'package:butterfly/src/generated/i18n/app_localizations.dart';
import 'package:butterfly/theme/components/components.dart';
import 'package:butterfly_api/butterfly_api.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../search_text.dart';
import '../style.dart';
import '../wheel_prefs.dart';
import '../floor_plan/floor_plan.dart';
import 'object_browse.dart';
import 'object_favorites.dart';
import 'object_history.dart';
import 'object_info.dart';
import 'object_library_settings.dart';
import 'object_pack_actions.dart';
import 'object_pack_manage.dart';
import 'object_pack_manager.dart';
import 'object_placement.dart';
import 'object_store.dart';

/// The largest info and favorite button on a tile: the touch target.
const kObjectTileButtonMax = 44.0;

/// Width of the object library on large screens.
const kObjectLibraryWidth = 360.0;

/// Screens narrower than this show the object library at full width.
const kObjectLibraryFullWidthBreakpoint = 600.0;

/// How long the object library takes to slide in or out.
const kObjectLibraryAnimation = Duration(milliseconds: 150);

/// Minimum tile size in the object grid at the standard density (see
/// [ObjectDensity]).
const kObjectTileMinWidth = 80.0;
const kObjectTileHeight = 112.0;
const _tileSpacing = 8.0;

/// Places the object library on the right edge and slides it in and out.
class ObjectLibraryLayer extends StatefulWidget {
  const ObjectLibraryLayer({
    super.key,
    required this.open,
    required this.editable,
    required this.onClose,
    required this.onPlace,
    this.loadPacks,
  });

  final bool open;
  final bool editable;
  final VoidCallback onClose;
  final ValueChanged<ObjectEntry> onPlace;

  /// Loads the packs; defaults to [loadObjectPacks].
  final Future<List<ObjectPack>> Function()? loadPacks;

  @override
  State<ObjectLibraryLayer> createState() => _ObjectLibraryLayerState();
}

class _ObjectLibraryLayerState extends State<ObjectLibraryLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: kObjectLibraryAnimation,
    value: widget.open ? 1 : 0,
  )..addStatusListener((_) => setState(() {}));

  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );

  /// Whether the panel opens on the left, away from the tool wheel.
  bool _left = false;

  @override
  void initState() {
    super.initState();
    if (widget.open) _chooseSide();
  }

  /// Puts the panel on the left when the wheel's center is in the right
  /// half of the screen. The saved position is the wheel's top left as a
  /// fraction of the free space, so its center is right of the middle
  /// exactly when that fraction is above one half, at any wheel size.
  Future<void> _chooseSide() async {
    final layout = await loadToolWheelLayout();
    final position = layout.position;
    final left =
        layout.mode == ToolWheelMode.wheel &&
        position != null &&
        position.dx > 0.5;
    if (mounted && left != _left) setState(() => _left = left);
  }

  @override
  void didUpdateWidget(ObjectLibraryLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open == oldWidget.open) return;
    if (widget.open) {
      _chooseSide();
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.open && _controller.isDismissed) {
      return const SizedBox.shrink();
    }
    final full =
        MediaQuery.sizeOf(context).width < kObjectLibraryFullWidthBreakpoint;
    final left = _left && !full;
    final slide = Tween(
      begin: Offset(left ? -1 : 1, 0),
      end: Offset.zero,
    ).animate(_curve);
    return Positioned.fill(
      child: SafeArea(
        child: Align(
          alignment: left ? Alignment.centerLeft : Alignment.centerRight,
          child: LayoutBuilder(
            builder: (context, constraints) => SizedBox(
              key: const ValueKey('amaze-object-library'),
              width: full ? constraints.maxWidth : kObjectLibraryWidth,
              height: constraints.maxHeight,
              child: SlideTransition(
                position: slide,
                child: Padding(
                  padding: EdgeInsets.all(full ? 0 : 8),
                  child: ObjectLibraryPanel(
                    editable: widget.editable,
                    onClose: widget.onClose,
                    onPlace: widget.onPlace,
                    loadPacks: widget.loadPacks,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The object library: the components of all packs, placed on the canvas by
/// a tap or a drag.
class ObjectLibraryPanel extends StatefulWidget {
  const ObjectLibraryPanel({
    super.key,
    required this.editable,
    required this.onClose,
    required this.onPlace,
    this.loadPacks,
    this.loadPackReport,
  });

  /// Whether the drawing can be edited. Tiles are disabled otherwise.
  final bool editable;
  final VoidCallback onClose;
  final ValueChanged<ObjectEntry> onPlace;
  final Future<List<ObjectPack>> Function()? loadPacks;

  /// Loads the packs and names those that failed; preferred over
  /// [loadPacks]. Defaults to [loadObjectPacksReporting].
  final Future<ObjectPackLoad> Function()? loadPackReport;

  @override
  State<ObjectLibraryPanel> createState() => _ObjectLibraryPanelState();
}

/// One line of the lazily built library list.
sealed class _Row {
  const _Row();
}

class _WidgetRow extends _Row {
  const _WidgetRow(this.build);

  final WidgetBuilder build;
}

class _TilesRow extends _Row {
  const _TilesRow(this.entries, this.keyPrefix);

  final List<ObjectEntry> entries;
  final String keyPrefix;
}

class _ObjectLibraryPanelState extends State<ObjectLibraryPanel> {
  final _scope = FocusScopeNode(debugLabel: 'amaze-object-library');
  final _search = TextEditingController();
  final _scroll = ScrollController();
  List<ObjectPack>? _packs;

  /// Every loaded object by `<packId>|<key>`.
  Map<String, ObjectEntry> _entries = const {};

  /// Names of the packs that could not be loaded (see [ObjectPackLoad]).
  List<String> _failedPacks = const [];

  /// Whether loading failed as a whole; the panel offers to try again.
  bool _loadFailed = false;
  ObjectFavorites _favorites = const ObjectFavorites();
  ObjectLibrarySettings _settings = const ObjectLibrarySettings();
  ObjectHistory _history = ObjectHistory.changes.value;

  /// Stored changes run one after another, each on the latest state, so a
  /// quick second tap never undoes the first and a failed one never stops
  /// the next.
  Future<void> _changes = Future.value();
  ObjectBrowseFilter _filter = const ObjectBrowseFilter();

  /// Packs and categories (`<packId>|<category>`) collapsed while a search
  /// or filter is set. Filtering opens everything; collapsing then lasts
  /// until the filters are cleared and never changes the saved state.
  final Set<String> _searchCollapsed = {};
  final Set<String> _searchCollapsedCategories = {};

  (Object?, Object?, Object?, Object?, Object?, Object?)? _browseKey;
  ObjectBrowseResult? _browseResult;
  (Object?, Object?, Object?)? _orderKey;
  List<ObjectPack> _visiblePacks = const [];

  @override
  void initState() {
    super.initState();
    ObjectHistory.changes.addListener(_onHistoryChanged);
    objectLibraryChanges.addListener(_onLibraryChanged);
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scope.requestFocus();
    });
  }

  void _onHistoryChanged() {
    if (mounted) setState(() => _history = ObjectHistory.changes.value);
  }

  /// A pack or object was saved, changed or deleted: load again in place,
  /// keeping the search, filters and scroll position.
  void _onLibraryChanged() {
    if (mounted) _load(quiet: true);
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet || _packs == null) {
      setState(() {
        _loadFailed = false;
        _packs = null;
      });
    }
    final loadPacks = widget.loadPacks;
    final loadReport =
        widget.loadPackReport ??
        (loadPacks == null
            ? () =>
                  loadObjectPacksReporting(context.read<ButterflyFileSystem>())
            : () async => (packs: await loadPacks(), failed: const <String>[]));
    try {
      final (report, favorites, settings, history) = await (
        loadReport(),
        ObjectFavorites.load(),
        ObjectLibrarySettings.load(),
        ObjectHistory.load(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _packs = report.packs;
        _entries = {
          for (final pack in report.packs)
            for (final entry in pack.objects) entry.favoriteId: entry,
        };
        _failedPacks = report.failed;
        _favorites = favorites;
        _settings = settings;
        _history = history;
      });
    } catch (e) {
      debugPrint('Could not load the objects: $e');
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  @override
  void dispose() {
    ObjectHistory.changes.removeListener(_onHistoryChanged);
    objectLibraryChanges.removeListener(_onLibraryChanged);
    _scope.dispose();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _setFilter(ObjectBrowseFilter filter) {
    final wasActive = _filter.isActive;
    final newQuery = filter.query != _filter.query;
    setState(() {
      if (!filter.isActive || !wasActive) {
        _searchCollapsed.clear();
        _searchCollapsedCategories.clear();
      }
      _filter = filter;
    });
    if (!newQuery) return;
    // A new search starts at the top of the results.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  void _onQueryChanged(String value) {
    final query = normalizeSearch(value);
    if (query == _filter.query) return;
    _setFilter(_filter.copyWith(query: query));
  }

  /// Clears the search and every filter. Preferences stay.
  void _resetFilters() {
    _search.clear();
    _setFilter(const ObjectBrowseFilter());
  }

  bool _packCollapsed(String packId) => _filter.isActive
      ? _searchCollapsed.contains(packId)
      : _favorites.isCollapsed(packId);

  bool _categoryCollapsed(String packId, String category) => _filter.isActive
      ? _searchCollapsedCategories.contains(
          ObjectLibrarySettings.categoryId(packId, category),
        )
      : _settings.isCategoryCollapsed(packId, category);

  void _toggleCollapsed(String packId) {
    if (!_filter.isActive) {
      _updateFavorites((favorites) => favorites.toggleCollapsed(packId));
      return;
    }
    setState(() {
      if (!_searchCollapsed.remove(packId)) _searchCollapsed.add(packId);
    });
  }

  void _toggleCategory(String packId, String category) {
    final id = ObjectLibrarySettings.categoryId(packId, category);
    if (!_filter.isActive) {
      _updateSettings((settings) {
        final collapsed = settings.collapsedCategories;
        return settings.copyWith(
          collapsedCategories: collapsed.contains(id)
              ? collapsed.where((e) => e != id).toList()
              : [...collapsed, id],
        );
      });
      return;
    }
    setState(() {
      if (!_searchCollapsedCategories.remove(id)) {
        _searchCollapsedCategories.add(id);
      }
    });
  }

  void _expandAll() {
    if (_filter.isActive) {
      setState(() {
        _searchCollapsed.clear();
        _searchCollapsedCategories.clear();
      });
      return;
    }
    _updateFavorites((favorites) => favorites.setCollapsed(const []));
    _updateSettings(
      (settings) => settings.copyWith(collapsedCategories: const []),
    );
  }

  void _collapseAll() {
    final ids = _visiblePacks.map((pack) => pack.id).toList();
    if (_filter.isActive) {
      setState(() => _searchCollapsed.addAll(ids));
      return;
    }
    _updateFavorites((favorites) => favorites.setCollapsed(ids));
  }

  /// Places [entry], or for a door or window, closes the panel and waits
  /// for a tap on a wall.
  void _place(ObjectEntry entry) {
    if (openingOf(entry.component) == null) return widget.onPlace(entry);
    final context = this.context;
    widget.onClose();
    armOpeningPlacement(context, entry);
  }

  /// Runs [action] after every change before it. A failure is reported
  /// and does not stop later changes. Completes with whether it worked.
  Future<bool> _enqueue(Future<void> Function() action) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final message = AppLocalizations.of(context).amazeObjectSaveFailed;
    final result = _changes
        .then((_) => action())
        .then<bool>(
          (_) => true,
          onError: (Object e) {
            debugPrint('Could not save the object library change: $e');
            messenger
              ?..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(message)));
            return false;
          },
        );
    _changes = result;
    return result;
  }

  /// Applies [change] to the latest favorites, after any change before it.
  /// If it can't be stored, the shown favorites stay as they were.
  Future<bool> _updateFavorites(
    Future<ObjectFavorites> Function(ObjectFavorites favorites) change,
  ) => _enqueue(() async {
    final next = await change(_favorites);
    _favorites = next;
    if (mounted) setState(() {});
  });

  /// Shows [change] at once and stores it; if it can't be stored, the
  /// previous settings come back.
  Future<bool> _updateSettings(
    ObjectLibrarySettings Function(ObjectLibrarySettings settings) change,
  ) => _enqueue(() async {
    final previous = _settings;
    final next = change(previous);
    if (mounted) setState(() => _settings = next);
    try {
      await next.save(previous);
    } catch (_) {
      if (mounted) setState(() => _settings = previous);
      _settings = previous;
      try {
        await previous.save(next);
      } catch (_) {}
      rethrow;
    }
  });

  Future<bool> _confirm(String question, String action) async {
    final loc = MaterialLocalizations.of(context);
    final result = await showLwDialog<bool>(
      context: context,
      builder: (context) => LwDialog(
        key: const ValueKey('amaze-objects-confirm'),
        title: action,
        content: Text(question),
        actions: [
          LwButton.quiet(
            key: const ValueKey('amaze-objects-confirm-cancel'),
            label: loc.cancelButtonLabel,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          LwButton.primary(
            key: const ValueKey('amaze-objects-confirm-ok'),
            label: action,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _resetPreferences() async {
    final loc = AppLocalizations.of(context);
    if (!await _confirm(
      loc.amazeObjectResetPreferencesQuestion,
      loc.amazeObjectResetPreferences,
    )) {
      return;
    }
    await _enqueue(() async {
      await ObjectLibrarySettings.reset();
      final (settings, favorites) = await (
        ObjectLibrarySettings.load(),
        ObjectFavorites.load(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _settings = settings;
        _favorites = favorites;
        _filter = _filter.copyWith(pack: ObjectPackFilter.all);
      });
    });
  }

  void _hidePack(ObjectPack pack) {
    if (_filter.pack.packId == pack.id) {
      _setFilter(_filter.copyWith(pack: ObjectPackFilter.all));
    }
    _updateSettings(
      (settings) => settings.isHidden(pack.id)
          ? settings
          : settings.copyWith(hiddenPacks: [...settings.hiddenPacks, pack.id]),
    );
  }

  Future<void> _showHiddenPacks() {
    final loc = AppLocalizations.of(context);
    return showLwDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final hidden = (_packs ?? const <ObjectPack>[])
              .where((pack) => _settings.isHidden(pack.id))
              .toList();
          return LwDialog(
            key: const ValueKey('amaze-objects-hidden-dialog'),
            title: loc.amazeObjectHiddenPacks,
            onClose: () => Navigator.of(context).pop(),
            content: hidden.isEmpty
                ? Text(loc.amazeObjectNoHiddenPacks)
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final pack in hidden)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(pack.name),
                          subtitle: Text(
                            loc.amazeObjectMatchCount(pack.objects.length),
                          ),
                          trailing: LwButton(
                            key: ValueKey(('amaze-objects-show-pack', pack.id)),
                            label: loc.amazeObjectShowPack,
                            onPressed: () async {
                              await _updateSettings(
                                (settings) => settings.copyWith(
                                  hiddenPacks: settings.hiddenPacks
                                      .where((id) => id != pack.id)
                                      .toList(),
                                ),
                              );
                              setDialogState(() {});
                            },
                          ),
                        ),
                    ],
                  ),
          );
        },
      ),
    );
  }

  void _showInfo(ObjectEntry entry) {
    final pack = _packs?.where((p) => p.id == entry.packId).firstOrNull;
    showObjectInfo(
      context,
      entry: entry,
      editable: widget.editable,
      favorite: _favorites.isFavorite(entry),
      unit: _settings.unit,
      onToggleFavorite: () async {
        await _updateFavorites((favorites) => favorites.toggleFavorite(entry));
        return _favorites.isFavorite(entry);
      },
      onShowPack: pack == null ? null : () => showObjectPackInfo(context, pack),
      onPlace: () => widget.onPlace(entry),
      actions: pack != null && pack.editable && pack.source == .user
          ? _objectActions(entry)
          : const [],
    );
  }

  /// What can be done with a saved object of the user's own pack.
  List<ObjectInfoAction> _objectActions(ObjectEntry entry) {
    final loc = AppLocalizations.of(context);
    ObjectInfoAction action(
      String id,
      String label,
      IconData icon,
      Future<Object?> Function(ObjectPackManager manager) run,
    ) => ObjectInfoAction(
      id: id,
      label: label,
      icon: icon,
      onPressed: () => run(objectPackManagerOf(context)),
    );
    return [
      action(
        'rename',
        loc.amazeObjectRename,
        PhosphorIconsLight.textAa,
        (manager) => renameObjectFlow(context, manager, entry),
      ),
      action(
        'duplicate',
        loc.amazeObjectDuplicate,
        PhosphorIconsLight.copy,
        (manager) => duplicateObjectFlow(context, manager, entry),
      ),
      action(
        'category',
        loc.amazeObjectChangeCategory,
        PhosphorIconsLight.folderSimple,
        (manager) => changeObjectCategoryFlow(context, manager, entry),
      ),
      action(
        'copy',
        loc.amazeObjectCopyToPack,
        PhosphorIconsLight.copySimple,
        (manager) => copyObjectToPackFlow(context, manager, entry),
      ),
      action(
        'delete',
        loc.amazeObjectDelete,
        PhosphorIconsLight.trash,
        (manager) => deleteObjectFlow(context, manager, entry),
      ),
    ];
  }

  Future<void> _managePacks() => showManagePacks(
    context,
    manager: objectPackManagerOf(context),
    bundled: [
      for (final pack in _packs ?? const <ObjectPack>[])
        if (pack.source == .bundled) pack,
    ],
    hidden: {..._settings.hiddenPacks},
    onSetHidden: (id, hidden) => _updateSettings(
      (settings) => settings.copyWith(
        hiddenPacks: hidden
            ? {...settings.hiddenPacks, id}.toList()
            : settings.hiddenPacks.where((other) => other != id).toList(),
      ),
    ),
  );

  /// Favorite packs first, then the user's packs alphabetically, the
  /// bundled packs and the core pack; hidden packs are left out.
  List<ObjectPack> _orderedPacks(List<ObjectPack> packs) {
    final key = (packs, _favorites.favoritePacks, _settings.hiddenPacks);
    if (_orderKey case final previous?
        when identical(previous.$1, key.$1) &&
            identical(previous.$2, key.$2) &&
            identical(previous.$3, key.$3)) {
      return _visiblePacks;
    }
    int rank(ObjectPack pack) => switch (pack.source) {
      .user => 0,
      .bundled => 1,
      .core => 2,
    };
    final sorted = packs.where((p) => !_settings.isHidden(p.id)).toList();
    mergeSort(
      sorted,
      compare: (a, b) {
        final byRank = rank(a).compareTo(rank(b));
        if (byRank != 0) return byRank;
        if (a.source != .user) return 0;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      },
    );
    _orderKey = key;
    return _visiblePacks = [
      ...sorted.where((p) => _favorites.isFavoritePack(p.id)),
      ...sorted.where((p) => !_favorites.isFavoritePack(p.id)),
    ];
  }

  /// The browse result, made again only when something it uses changed.
  ObjectBrowseResult _browse(List<ObjectPack> packs) {
    final key = (
      packs,
      _filter,
      _settings.sort,
      _filter.favoritesOnly ? _favorites.favorites : null,
      _settings.sort == ObjectSort.mostUsed ||
              _settings.sort == ObjectSort.recentlyUsed
          ? _history
          : null,
      null,
    );
    final previous = _browseKey;
    final result = _browseResult;
    if (result != null &&
        previous != null &&
        identical(previous.$1, key.$1) &&
        identical(previous.$2, key.$2) &&
        previous.$3 == key.$3 &&
        identical(previous.$4, key.$4) &&
        identical(previous.$5, key.$5)) {
      return result;
    }
    _browseKey = key;
    return _browseResult = browseObjects(
      packs,
      filter: _filter,
      sort: _settings.sort,
      favorites: _favorites,
      history: _history,
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = AmazeStyle.linewild(context);
    final loc = AppLocalizations.of(context);
    final packs = _packs;
    final visible = packs == null ? null : _orderedPacks(packs);
    final result = visible == null ? null : _browse(visible);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
      },
      child: FocusScope(
        node: _scope,
        child: LinewildGlassPanel(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        loc.amazeObjects,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: style.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                    _buildOptions(context, style, loc),
                    IconButton(
                      key: const ValueKey('amaze-objects-close'),
                      tooltip: MaterialLocalizations.of(context)
                          .closeButtonTooltip,
                      onPressed: widget.onClose,
                      icon: PhosphorIcon(
                        PhosphorIconsLight.x,
                        color: style.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: LwTextField(
                  key: const ValueKey('amaze-objects-search'),
                  controller: _search,
                  onChanged: _onQueryChanged,
                  search: true,
                  hint: loc.amazeSearchObjects,
                  clearTooltip: loc.amazeClearSearch,
                ),
              ),
              if (visible != null && visible.isNotEmpty && result != null)
                _buildFilters(context, style, loc, visible, result),
              Divider(height: 1, color: style.outline),
              Expanded(child: _buildContent(context, style, loc, result)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _check(bool selected) => SizedBox.square(
    dimension: 18,
    child: selected
        ? const PhosphorIcon(PhosphorIconsLight.check, size: 18)
        : null,
  );

  Widget _buildOptions(
    BuildContext context,
    AmazeStyle style,
    AppLocalizations loc,
  ) {
    final settings = _settings;
    final ready = _packs != null;
    String densityLabel(ObjectDensity density) => switch (density) {
      .compact => loc.amazeObjectDensityCompact,
      .standard => loc.amazeObjectDensityStandard,
      .large => loc.amazeObjectDensityLarge,
    };
    return MenuAnchor(
      menuChildren: [
        MenuItemButton(
          key: const ValueKey('amaze-objects-create-pack'),
          leadingIcon: const PhosphorIcon(PhosphorIconsLight.plus),
          onPressed: () =>
              createPackFlow(context, objectPackManagerOf(context)),
          child: Text(loc.amazeObjectCreatePack),
        ),
        MenuItemButton(
          key: const ValueKey('amaze-objects-manage-packs'),
          leadingIcon: const PhosphorIcon(PhosphorIconsLight.package),
          onPressed: _managePacks,
          child: Text(loc.amazeObjectManagePacks),
        ),
        MenuItemButton(
          key: const ValueKey('amaze-objects-import-pack'),
          leadingIcon: const PhosphorIcon(PhosphorIconsLight.downloadSimple),
          onPressed: () =>
              importPackFlow(context, objectPackManagerOf(context)),
          child: Text(loc.amazeObjectImportPack),
        ),
        MenuItemButton(
          key: const ValueKey('amaze-objects-export-packs'),
          leadingIcon: const PhosphorIcon(PhosphorIconsLight.export),
          onPressed: () =>
              exportPacksFlow(context, objectPackManagerOf(context)),
          child: Text(loc.amazeObjectExportPacks),
        ),
        const Divider(height: 1),
        SubmenuButton(
          key: const ValueKey('amaze-objects-density'),
          menuChildren: [
            for (final density in ObjectDensity.values)
              MenuItemButton(
                key: ValueKey('amaze-objects-density-${density.name}'),
                leadingIcon: _check(settings.density == density),
                onPressed: () => _updateSettings(
                  (settings) => settings.copyWith(density: density),
                ),
                child: Text(densityLabel(density)),
              ),
          ],
          child: Text(loc.amazeObjectDensity),
        ),
        SubmenuButton(
          key: const ValueKey('amaze-objects-units'),
          menuChildren: [
            for (final unit in ObjectLengthUnit.values)
              MenuItemButton(
                key: ValueKey('amaze-objects-unit-${unit.name}'),
                leadingIcon: _check(settings.unit == unit),
                onPressed: () => _updateSettings(
                  (settings) => settings.copyWith(unit: unit),
                ),
                child: Text(objectUnitLabel(unit, loc)),
              ),
          ],
          child: Text(loc.amazeObjectUnits),
        ),
        const Divider(height: 1),
        MenuItemButton(
          key: const ValueKey('amaze-objects-expand-all'),
          onPressed: ready ? _expandAll : null,
          child: Text(loc.amazeObjectExpandAll),
        ),
        MenuItemButton(
          key: const ValueKey('amaze-objects-collapse-all'),
          onPressed: ready ? _collapseAll : null,
          child: Text(loc.amazeObjectCollapseAll),
        ),
        MenuItemButton(
          key: const ValueKey('amaze-objects-hidden-packs'),
          onPressed: ready ? _showHiddenPacks : null,
          child: Text(loc.amazeObjectHiddenPacks),
        ),
        const Divider(height: 1),
        CheckboxMenuButton(
          key: const ValueKey('amaze-objects-show-recent'),
          value: settings.showRecent,
          onChanged: (value) => _updateSettings(
            (settings) => settings.copyWith(showRecent: value ?? false),
          ),
          child: Text(loc.amazeObjectShowRecent),
        ),
        CheckboxMenuButton(
          key: const ValueKey('amaze-objects-show-frequent'),
          value: settings.showFrequent,
          onChanged: (value) => _updateSettings(
            (settings) => settings.copyWith(showFrequent: value ?? false),
          ),
          child: Text(loc.amazeObjectShowFrequent),
        ),
        MenuItemButton(
          key: const ValueKey('amaze-objects-clear-recent'),
          onPressed: () async {
            if (await _confirm(
              loc.amazeObjectClearRecentQuestion,
              loc.amazeObjectClearRecent,
            )) {
              await ObjectHistory.clearRecent();
            }
          },
          child: Text(loc.amazeObjectClearRecent),
        ),
        MenuItemButton(
          key: const ValueKey('amaze-objects-reset-usage'),
          onPressed: () async {
            if (await _confirm(
              loc.amazeObjectResetUsageQuestion,
              loc.amazeObjectResetUsage,
            )) {
              await ObjectHistory.resetUsage();
            }
          },
          child: Text(loc.amazeObjectResetUsage),
        ),
        MenuItemButton(
          key: const ValueKey('amaze-objects-clear-favorites'),
          onPressed: () async {
            if (await _confirm(
              loc.amazeObjectClearFavoritesQuestion,
              loc.amazeObjectClearFavorites,
            )) {
              await _updateFavorites((favorites) => favorites.clearFavorites());
            }
          },
          child: Text(loc.amazeObjectClearFavorites),
        ),
        const Divider(height: 1),
        MenuItemButton(
          key: const ValueKey('amaze-objects-reset-preferences'),
          onPressed: _resetPreferences,
          child: Text(loc.amazeObjectResetPreferences),
        ),
      ],
      builder: (context, controller, _) => IconButton(
        key: const ValueKey('amaze-objects-options'),
        tooltip: loc.amazeObjectLibraryOptions,
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
        icon: PhosphorIcon(
          PhosphorIconsLight.dotsThreeVertical,
          color: style.onSurface,
        ),
      ),
    );
  }

  /// A chip that opens a menu of [options] (label, selected, key, action).
  Widget _menuChip({
    required Key key,
    required String tooltip,
    required String label,
    required Widget icon,
    required bool active,
    required List<(String, bool, Key, VoidCallback)> options,
  }) {
    return MenuAnchor(
      menuChildren: [
        for (final (text, selected, itemKey, onPressed) in options)
          MenuItemButton(
            key: itemKey,
            leadingIcon: _check(selected),
            onPressed: onPressed,
            child: Text(text),
          ),
      ],
      builder: (context, controller, _) => FilterChip(
        key: key,
        tooltip: tooltip,
        avatar: icon,
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        selected: active,
        showCheckmark: false,
        onSelected: (_) =>
            controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }

  Widget _buildFilters(
    BuildContext context,
    AmazeStyle style,
    AppLocalizations loc,
    List<ObjectPack> visible,
    ObjectBrowseResult result,
  ) {
    final filter = _filter;
    final category = filter.category;
    final categoryLabel = switch (category) {
      null => loc.amazeObjectAllCategories,
      kUncategorizedFilter => loc.amazeObjectUncategorized,
      _ => category,
    };
    final hasBundled = visible.any((p) => p.source == .bundled);
    final hasInstalled = visible.any((p) => p.source != .bundled);
    final packLabel = switch (filter.pack.kind) {
      .all => loc.amazeObjectAllPacks,
      .bundled => loc.amazeObjectBundledPacks,
      .installed => loc.amazeObjectInstalledPacks,
      .pack =>
        visible.where((p) => p.id == filter.pack.packId).firstOrNull?.name ??
            loc.amazeObjectAllPacks,
    };
    String sortLabel(ObjectSort sort) => switch (sort) {
      .authored => loc.amazeObjectSortAuthored,
      .nameAscending => loc.amazeObjectSortNameAscending,
      .nameDescending => loc.amazeObjectSortNameDescending,
      .mostUsed => loc.amazeObjectSortMostUsed,
      .recentlyUsed => loc.amazeObjectSortRecentlyUsed,
    };
    void setPack(ObjectPackFilter pack) =>
        _setFilter(_filter.copyWith(pack: pack));
    final chips = <Widget>[
      _menuChip(
        key: const ValueKey('amaze-objects-category-filter'),
        tooltip: loc.amazeObjectFilterCategory,
        label: categoryLabel,
        icon: const PhosphorIcon(PhosphorIconsLight.funnel, size: 16),
        active: category != null,
        options: [
          (
            loc.amazeObjectAllCategories,
            category == null,
            const ValueKey(('amaze-objects-category-option', '*')),
            () => _setFilter(_filter.copyWith(category: () => null)),
          ),
          for (final name in result.categories)
            (
              name,
              category == name,
              ValueKey(('amaze-objects-category-option', name)),
              () => _setFilter(_filter.copyWith(category: () => name)),
            ),
          if (result.hasUncategorized)
            (
              loc.amazeObjectUncategorized,
              category == kUncategorizedFilter,
              const ValueKey((
                'amaze-objects-category-option',
                kUncategorizedFilter,
              )),
              () => _setFilter(
                _filter.copyWith(category: () => kUncategorizedFilter),
              ),
            ),
        ],
      ),
      _menuChip(
        key: const ValueKey('amaze-objects-pack-filter'),
        tooltip: loc.pack,
        label: packLabel,
        icon: const PhosphorIcon(PhosphorIconsLight.package, size: 16),
        active: filter.pack != ObjectPackFilter.all,
        options: [
          (
            loc.amazeObjectAllPacks,
            filter.pack == ObjectPackFilter.all,
            const ValueKey(('amaze-objects-pack-option', '*')),
            () => setPack(ObjectPackFilter.all),
          ),
          if (hasBundled)
            (
              loc.amazeObjectBundledPacks,
              filter.pack == ObjectPackFilter.bundled,
              const ValueKey(('amaze-objects-pack-option', 'bundled')),
              () => setPack(ObjectPackFilter.bundled),
            ),
          if (hasInstalled)
            (
              loc.amazeObjectInstalledPacks,
              filter.pack == ObjectPackFilter.installed,
              const ValueKey(('amaze-objects-pack-option', 'installed')),
              () => setPack(ObjectPackFilter.installed),
            ),
          for (final pack in visible)
            (
              pack.name,
              filter.pack == ObjectPackFilter.pack(pack.id),
              ValueKey(('amaze-objects-pack-option', 'pack:${pack.id}')),
              () => setPack(ObjectPackFilter.pack(pack.id)),
            ),
        ],
      ),
      _menuChip(
        key: const ValueKey('amaze-objects-sort'),
        tooltip: loc.amazeObjectSort,
        label: sortLabel(_settings.sort),
        icon: const PhosphorIcon(PhosphorIconsLight.sortAscending, size: 16),
        active: _settings.sort != ObjectSort.authored,
        options: [
          for (final sort in ObjectSort.values)
            (
              sortLabel(sort),
              _settings.sort == sort,
              ValueKey('amaze-objects-sort-${sort.name}'),
              () =>
                  _updateSettings((settings) => settings.copyWith(sort: sort)),
            ),
        ],
      ),
      FilterChip(
        key: const ValueKey('amaze-objects-favorites-only'),
        avatar: PhosphorIcon(
          filter.favoritesOnly
              ? PhosphorIconsFill.star
              : PhosphorIconsLight.star,
          size: 16,
        ),
        label: Text(loc.amazeObjectFavoritesOnly),
        selected: filter.favoritesOnly,
        showCheckmark: false,
        onSelected: (value) =>
            _setFilter(_filter.copyWith(favoritesOnly: value)),
      ),
    ];
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Wrapped, not scrolled, so no filter hides past the edge.
          Wrap(
            key: const ValueKey('amaze-objects-filters'),
            spacing: 6,
            runSpacing: 4,
            children: chips,
          ),
          SizedBox(
            height: 32,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    loc.amazeObjectMatchCount(result.total),
                    key: const ValueKey('amaze-objects-total'),
                    style: textTheme.labelMedium?.copyWith(color: style.muted),
                  ),
                ),
                if (filter.isActive)
                  TextButton(
                    key: const ValueKey('amaze-objects-reset-filters'),
                    onPressed: _resetFilters,
                    child: Text(loc.amazeObjectResetFilters),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _message(
    AmazeStyle style,
    String text,
    Key key, {
    String? detail,
    Widget? action,
  }) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            key: key,
            textAlign: TextAlign.center,
            style: TextStyle(color: style.muted),
          ),
          if (detail != null) ...[
            const SizedBox(height: 8),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: TextStyle(color: style.muted),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 12), action],
        ],
      ),
    ),
  );

  Widget _buildContent(
    BuildContext context,
    AmazeStyle style,
    AppLocalizations loc,
    ObjectBrowseResult? result,
  ) {
    if (_loadFailed) {
      return _message(
        style,
        loc.amazeObjectsLoadFailed,
        const ValueKey('amaze-objects-load-failed'),
        action: OutlinedButton(
          key: const ValueKey('amaze-objects-retry'),
          onPressed: _load,
          child: Text(loc.amazeTryAgain),
        ),
      );
    }
    final packs = _packs;
    if (packs == null || result == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final Widget? warning = _failedPacks.isEmpty
        ? null
        : Padding(
            key: const ValueKey('amaze-objects-packs-failed'),
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PhosphorIcon(
                  PhosphorIconsLight.warning,
                  size: 18,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    loc.amazeObjectPacksFailed(
                      _failedPacks.length,
                      _failedPacks
                          .map((name) => name.isEmpty ? loc.packs : name)
                          .join(', '),
                    ),
                    style: TextStyle(color: style.onSurface),
                  ),
                ),
              ],
            ),
          );
    Widget withWarning(Widget child) => warning == null
        ? child
        : ListView(
            key: const ValueKey('amaze-objects-scroll'),
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
            children: [warning, child],
          );
    if (packs.isEmpty) {
      return withWarning(
        _message(
          style,
          loc.amazeNoObjectsYet,
          const ValueKey('amaze-objects-empty'),
        ),
      );
    }
    if (_visiblePacks.isEmpty) {
      // Every pack is hidden: always offer the way back.
      return withWarning(
        _message(
          style,
          loc.amazeObjectAllPacksHidden,
          const ValueKey('amaze-objects-all-hidden'),
          action: OutlinedButton(
            key: const ValueKey('amaze-objects-show-hidden'),
            onPressed: _showHiddenPacks,
            child: Text(loc.amazeObjectShowHiddenPacks),
          ),
        ),
      );
    }
    final rows = _rows(context, style, loc, result);
    if (result.packs.isEmpty && rows.isEmpty) {
      final noFavorites = _filter.favoritesOnly && _favorites.favorites.isEmpty;
      return withWarning(
        _message(
          style,
          noFavorites ? loc.amazeObjectNoFavorites : loc.amazeNoObjectsFound,
          const ValueKey('amaze-objects-no-results'),
          detail: noFavorites ? null : loc.amazeObjectNoMatchesHint,
          action: TextButton(
            key: const ValueKey('amaze-objects-empty-reset'),
            onPressed: _resetFilters,
            child: Text(loc.amazeObjectResetFilters),
          ),
        ),
      );
    }
    return FocusTraversalGroup(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final density = _settings.density;
          const padding = 24.0;
          final width = constraints.maxWidth - padding;
          final columns =
              ((width + _tileSpacing) / (density.minWidth + _tileSpacing))
                  .floor()
                  .clamp(1, 12);
          final tileWidth = (width - (columns - 1) * _tileSpacing) / columns;
          final lines = <_Row>[
            if (warning != null) _WidgetRow((_) => warning),
            for (final row in rows)
              if (row is _TilesRow)
                for (var i = 0; i < row.entries.length; i += columns)
                  _TilesRow(
                    row.entries.sublist(
                      i,
                      (i + columns).clamp(0, row.entries.length),
                    ),
                    row.keyPrefix,
                  )
              else
                row,
          ];
          return ListView.builder(
            key: const ValueKey('amaze-objects-scroll'),
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
            itemCount: lines.length,
            itemBuilder: (context, index) => switch (lines[index]) {
              _WidgetRow(:final build) => build(context),
              _TilesRow(:final entries, :final keyPrefix) => Padding(
                padding: const EdgeInsets.only(bottom: _tileSpacing),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, entry) in entries.indexed) ...[
                      if (i > 0) const SizedBox(width: _tileSpacing),
                      SizedBox(
                        width: tileWidth,
                        height: density.height,
                        child: _tile(entry, keyPrefix),
                      ),
                    ],
                  ],
                ),
              ),
            },
          );
        },
      ),
    );
  }

  /// The rows of the list, with every tile group whole; the list cuts the
  /// groups into lines of tiles.
  List<_Row> _rows(
    BuildContext context,
    AmazeStyle style,
    AppLocalizations loc,
    ObjectBrowseResult result,
  ) {
    final rows = <_Row>[];
    final filtering = _filter.isActive;
    if (widget.editable && !filtering) {
      rows.add(
        _WidgetRow(
          (context) => Padding(
            key: const ValueKey('amaze-objects-hint'),
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
            child: Text(
              loc.amazeObjectPlacementHint,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: style.muted),
            ),
          ),
        ),
      );
    }
    // Quick access: only without filters, so no object shows twice in what
    // the filters found.
    if (!filtering) {
      final hidden = _settings.hiddenPacks.toSet();
      List<ObjectEntry> resolve(Iterable<String> ids) => ObjectHistory.resolve(
        ids,
        _entries,
      ).where((entry) => !hidden.contains(entry.packId)).toList();
      void section(
        String key,
        String prefix,
        String title,
        List<ObjectEntry> entries,
      ) {
        if (entries.isEmpty) return;
        rows
          ..add(
            _WidgetRow(
              (context) =>
                  _Heading(key: ValueKey(key), text: title, style: style),
            ),
          )
          ..add(_TilesRow(entries, prefix));
      }

      if (_settings.showRecent) {
        section(
          'amaze-objects-recent',
          'amaze-object-recent',
          loc.amazeObjectRecent,
          resolve(_history.recent),
        );
      }
      if (_settings.showFrequent) {
        section(
          'amaze-objects-frequent',
          'amaze-object-frequent',
          loc.amazeObjectFrequent,
          resolve(_history.frequent()),
        );
      }
      section(
        'amaze-objects-favorites',
        'amaze-object-favorite',
        loc.amazeFavorites,
        resolve(_favorites.favorites),
      );
    }
    for (final packResult in result.packs) {
      final pack = packResult.pack;
      final collapsed = _packCollapsed(pack.id);
      rows.add(
        _WidgetRow(
          (context) => _PackHeader(
            key: ValueKey(('amaze-object-pack', pack.id)),
            pack: pack,
            style: style,
            collapsed: collapsed,
            count: filtering
                ? loc.amazeObjectCountFiltered(
                    packResult.matched,
                    pack.objects.length,
                  )
                : '${pack.objects.length}',
            favorite: _favorites.isFavoritePack(pack.id),
            onToggle: () => _toggleCollapsed(pack.id),
            onToggleFavorite: () => _updateFavorites(
              (favorites) => favorites.toggleFavoritePack(pack.id),
            ),
            onHide: () => _hidePack(pack),
            onInfo: () => showObjectPackInfo(context, pack),
          ),
        ),
      );
      if (collapsed) continue;
      for (final group in packResult.groups) {
        final category = group.category;
        if (category != null) {
          final categoryCollapsed = _categoryCollapsed(pack.id, category);
          rows.add(
            _WidgetRow(
              (context) => _CategoryHeading(
                key: ValueKey(('amaze-object-category', pack.id, category)),
                packId: pack.id,
                text: category,
                style: style,
                collapsed: categoryCollapsed,
                count: filtering
                    ? loc.amazeObjectCategoryCount(
                        group.entries.length,
                        group.total,
                      )
                    : '${group.total}',
                onToggle: () => _toggleCategory(pack.id, category),
              ),
            ),
          );
          if (categoryCollapsed) continue;
        }
        rows.add(_TilesRow(group.entries, 'amaze-object'));
      }
    }
    return rows;
  }

  Widget _tile(ObjectEntry entry, String keyPrefix) => _ObjectTile(
    key: ValueKey((keyPrefix, entry.packId, entry.key)),
    starKey: ValueKey(('$keyPrefix-star', entry.packId, entry.key)),
    infoKey: ValueKey(('$keyPrefix-info', entry.packId, entry.key)),
    entry: entry,
    editable: widget.editable,
    favorite: _favorites.isFavorite(entry),
    onPlace: () => _place(entry),
    onToggleFavorite: () =>
        _updateFavorites((favorites) => favorites.toggleFavorite(entry)),
    onInfo: () => _showInfo(entry),
  );
}

class _Heading extends StatelessWidget {
  const _Heading({super.key, required this.text, required this.style});

  final String text;
  final AmazeStyle style;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(color: style.onSurface, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _CategoryHeading extends StatelessWidget {
  const _CategoryHeading({
    super.key,
    required this.packId,
    required this.text,
    required this.style,
    required this.collapsed,
    required this.count,
    required this.onToggle,
  });

  final String packId, text, count;
  final AmazeStyle style;
  final bool collapsed;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final labelStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: style.muted,
      letterSpacing: 1.2,
      fontWeight: FontWeight.w600,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Semantics(
        expanded: !collapsed,
        child: InkWell(
          onTap: onToggle,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  PhosphorIcon(
                    collapsed
                        ? PhosphorIconsLight.caretRight
                        : PhosphorIconsLight.caretDown,
                    size: 12,
                    color: style.muted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      text.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: labelStyle,
                    ),
                  ),
                  Text(
                    count,
                    key: ValueKey((
                      'amaze-object-category-count',
                      packId,
                      text,
                    )),
                    style: labelStyle,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PackHeader extends StatelessWidget {
  const _PackHeader({
    super.key,
    required this.pack,
    required this.style,
    required this.collapsed,
    required this.count,
    required this.favorite,
    required this.onToggle,
    required this.onToggleFavorite,
    required this.onHide,
    required this.onInfo,
  });

  final ObjectPack pack;
  final AmazeStyle style;

  /// The number of objects, or while filtering, matches of all.
  final String count;
  final bool collapsed, favorite;
  final VoidCallback onToggle, onToggleFavorite, onHide, onInfo;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final loc = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: InkWell(
        onTap: onToggle,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            children: [
              PhosphorIcon(
                collapsed
                    ? PhosphorIconsLight.caretRight
                    : PhosphorIconsLight.caretDown,
                size: 16,
                color: style.muted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  pack.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    color: style.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                count,
                key: ValueKey(('amaze-object-pack-count', pack.id)),
                style: textTheme.labelMedium?.copyWith(color: style.muted),
              ),
              IconButton(
                key: ValueKey(('amaze-object-pack-star', pack.id)),
                isSelected: favorite,
                onPressed: onToggleFavorite,
                icon: PhosphorIcon(
                  PhosphorIconsLight.star,
                  size: 18,
                  color: style.muted,
                ),
                selectedIcon: PhosphorIcon(
                  PhosphorIconsFill.star,
                  size: 18,
                  color: style.accent,
                ),
              ),
              MenuAnchor(
                menuChildren: [
                  MenuItemButton(
                    key: ValueKey(('amaze-object-pack-info', pack.id)),
                    leadingIcon: const PhosphorIcon(
                      PhosphorIconsLight.info,
                      size: 18,
                    ),
                    onPressed: onInfo,
                    child: Text(loc.amazeObjectPackInfo),
                  ),
                  MenuItemButton(
                    key: ValueKey(('amaze-object-pack-hide', pack.id)),
                    leadingIcon: const PhosphorIcon(
                      PhosphorIconsLight.eyeSlash,
                      size: 18,
                    ),
                    onPressed: onHide,
                    child: Text(loc.amazeObjectHidePack),
                  ),
                ],
                builder: (context, controller, _) => IconButton(
                  key: ValueKey(('amaze-object-pack-menu', pack.id)),
                  tooltip: loc.amazeObjectPackOptions,
                  onPressed: () => controller.isOpen
                      ? controller.close()
                      : controller.open(),
                  icon: PhosphorIcon(
                    PhosphorIconsLight.dotsThree,
                    size: 18,
                    color: style.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ObjectTile extends StatelessWidget {
  const _ObjectTile({
    super.key,
    required this.starKey,
    required this.infoKey,
    required this.entry,
    required this.editable,
    required this.favorite,
    required this.onPlace,
    required this.onToggleFavorite,
    required this.onInfo,
  });

  final Key starKey, infoKey;
  final ObjectEntry entry;
  final bool editable, favorite;
  final VoidCallback onPlace, onToggleFavorite, onInfo;

  @override
  Widget build(BuildContext context) {
    final style = AmazeStyle.linewild(context);
    final loc = AppLocalizations.of(context);
    final picture = objectStaysPicture(entry.component);
    // What the user should know before placing it; a read-only tile says
    // why it can't be used.
    final notes = editable
        ? [
            if (openingOf(entry.component) != null) loc.amazeObjectGoesInWall,
            if (picture) loc.amazeObjectStaysPicture,
          ]
        : [loc.amazeObjectReadOnly];
    // The full name first: tiles cut long names.
    final tooltip = [entry.name, ...notes].join('\n');
    Widget tile = Material(
      color: style.surfaceVariant,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: editable ? onPlace : null,
        child: Opacity(
          opacity: editable ? 1 : 0.5,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
            child: Column(
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: ObjectPreview(component: entry.component),
                      ),
                      if (picture)
                        Positioned(
                          left: 2,
                          bottom: 0,
                          child: PhosphorIcon(
                            PhosphorIconsLight.image,
                            key: const ValueKey('amaze-object-picture-badge'),
                            size: 14,
                            color: style.muted,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  entry.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: style.onSurface),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // Screen readers get the full name and the notes, whatever the tile
    // shows.
    tile = Semantics(
      container: true,
      button: true,
      enabled: editable,
      label: entry.name,
      hint: notes.isEmpty ? null : notes.join('. '),
      onTap: editable ? onPlace : null,
      excludeSemantics: true,
      child: tile,
    );
    if (editable) {
      tile = CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.enter): onPlace,
          const SingleActivator(LogicalKeyboardKey.numpadEnter): onPlace,
        },
        child: tile,
      );
      final feedback = Transform.translate(
        offset: const Offset(-36, -36),
        child: Opacity(
          opacity: 0.6,
          child: SizedBox.square(
            dimension: 72,
            child: ObjectPreview(component: entry.component),
          ),
        ),
      );
      // On touch a long press starts the drag, so the tooltip shows on
      // hover only; the info button shows the full name on touch.
      tile = _TouchObjectDraggable(
        data: entry,
        feedback: feedback,
        child: _MouseObjectDraggable(
          data: entry,
          feedback: feedback,
          child: Tooltip(
            message: tooltip,
            triggerMode: TooltipTriggerMode.manual,
            excludeFromSemantics: true,
            child: tile,
          ),
        ),
      );
    } else {
      tile = Tooltip(message: tooltip, excludeFromSemantics: true, child: tile);
    }
    // Each corner button gets half the tile's width, from 32 up to the
    // 44 px touch target: 36 on compact, 40 on standard and 44 on large
    // tiles. Two halves never overlap, and the middle of the tile stays
    // free for placing and dragging.
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = (constraints.maxWidth / 2)
            .clamp(32.0, kObjectTileButtonMax)
            .floorToDouble();
        Widget corner(Widget child) =>
            SizedBox.square(dimension: side, child: child);
        final buttonSize = BoxConstraints.tightFor(width: side, height: side);
        return Stack(
          children: [
            Positioned.fill(child: tile),
            Positioned(
              top: 0,
              left: 0,
              child: corner(
                IconButton(
                  key: infoKey,
                  tooltip: loc.amazeObjectInfo,
                  padding: EdgeInsets.zero,
                  constraints: buttonSize,
                  onPressed: onInfo,
                  icon: PhosphorIcon(
                    PhosphorIconsLight.info,
                    size: 16,
                    color: style.muted,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: corner(
                IconButton(
                  key: starKey,
                  padding: EdgeInsets.zero,
                  constraints: buttonSize,
                  isSelected: favorite,
                  onPressed: onToggleFavorite,
                  icon: PhosphorIcon(
                    PhosphorIconsLight.star,
                    size: 16,
                    color: style.muted,
                  ),
                  selectedIcon: PhosphorIcon(
                    PhosphorIconsFill.star,
                    size: 16,
                    color: style.accent,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

const _touchDevices = {
  PointerDeviceKind.touch,
  PointerDeviceKind.stylus,
  PointerDeviceKind.invertedStylus,
};

/// Starts a drag after a long press, for touch and stylus.
class _TouchObjectDraggable extends LongPressDraggable<ObjectEntry> {
  const _TouchObjectDraggable({
    required super.data,
    required super.feedback,
    required super.child,
  }) : super(dragAnchorStrategy: pointerDragAnchorStrategy);

  @override
  DelayedMultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback onStart,
  ) => DelayedMultiDragGestureRecognizer(
    delay: delay,
    supportedDevices: _touchDevices,
  )..onStart = onStart;
}

/// Starts a drag at once, for the mouse.
class _MouseObjectDraggable extends Draggable<ObjectEntry> {
  const _MouseObjectDraggable({
    required super.data,
    required super.feedback,
    required super.child,
  }) : super(dragAnchorStrategy: pointerDragAnchorStrategy);

  @override
  MultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback onStart,
  ) => ImmediateMultiDragGestureRecognizer(
    supportedDevices: const {PointerDeviceKind.mouse},
  )..onStart = onStart;
}

/// The preview of a component: its thumbnail, else its first element when
/// that is an SVG data URI, else a generic shapes icon.
class ObjectPreview extends StatelessWidget {
  const ObjectPreview({super.key, required this.component});

  final ButterflyComponent component;

  static final _svgCache = Expando<_SvgBytes>('objectPreviewSvg');

  /// The SVG of the first element of [component], decoded once per
  /// component instance, so rebuilding a tile never decodes it again and
  /// the SVG cache sees the same bytes.
  static Uint8List? svgData(ButterflyComponent component) =>
      (_svgCache[component] ??= _SvgBytes(_decodeSvg(component))).bytes;

  static Uint8List? _decodeSvg(ButterflyComponent component) {
    final first = component.elements.firstOrNull;
    if (first is! SvgElement || !first.source.startsWith('data:')) return null;
    try {
      return UriData.parse(first.source).contentAsBytes();
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = AmazeStyle.linewild(context);
    final fallback = Center(
      child: PhosphorIcon(
        PhosphorIconsLight.shapes,
        key: const ValueKey('amaze-object-preview-icon'),
        size: 32,
        color: style.muted,
      ),
    );
    final thumbnail = component.thumbnail;
    if (thumbnail != null && thumbnail.isNotEmpty) {
      return Image.memory(
        thumbnail,
        key: const ValueKey('amaze-object-preview-image'),
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => fallback,
      );
    }
    final svg = svgData(component);
    if (svg != null) {
      return SvgPicture.memory(
        svg,
        key: const ValueKey('amaze-object-preview-svg'),
        fit: BoxFit.contain,
      );
    }
    return fallback;
  }
}

/// A cached decode result, which may be null.
class _SvgBytes {
  const _SvgBytes(this.bytes);

  final Uint8List? bytes;
}
