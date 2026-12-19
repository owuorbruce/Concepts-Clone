import 'dart:convert';

import 'package:butterfly/brushes/brush_preview.dart';
import 'package:butterfly/brushes/brush_registry.dart';
import 'package:butterfly/bloc/document_bloc.dart';
import 'package:butterfly/cubits/settings.dart';
import 'package:butterfly/handlers/handler.dart';
import 'package:butterfly/src/generated/i18n/app_localizations.dart';
import 'package:butterfly/visualizer/tool.dart';
import 'package:butterfly_api/butterfly_api.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_leap/material_leap.dart';
import 'package:butterfly/theme/components/components.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import 'icons.dart';
import 'library.dart';
import 'style.dart';
import 'search_text.dart';
import 'test_pad.dart';
import 'tool_preview.dart';
import 'tool_slots.dart';

/// Width of the brush library sidebar.
const kBrushLibraryWidth = 360.0;

/// The brush library: picks the brush or tool of one wheel slot.
///
/// Shows the slot's current tool at the top, then the basic brushes, the
/// tools and the brush market in one scroll view. A market pack opens a
/// small sheet with its brushes.
class BrushLibrarySidebar extends StatefulWidget {
  const BrushLibrarySidebar({
    super.key,
    required this.slot,
    required this.onSelect,
    required this.onClose,
    this.onSelectTool,
    this.onSlotOptions,
  });

  /// The slot (0 to 7) the library picks for.
  final int slot;

  final ValueChanged<LibraryEntry> onSelect;
  final VoidCallback onClose;

  /// Puts a tool from [slotToolCatalog] into the slot. Without it the
  /// library has no "More tools".
  final ValueChanged<Tool>? onSelectTool;

  /// Opens the slot menu (settings, move, replace, remove). It is only
  /// offered while the slot holds a tool.
  final VoidCallback? onSlotOptions;

  @override
  State<BrushLibrarySidebar> createState() => _BrushLibrarySidebarState();
}

class _BrushLibrarySidebarState extends State<BrushLibrarySidebar> {
  bool _marketOpen = false;
  LibraryEntry? _openPack;
  String _query = '';
  final _search = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    final changed = normalizeSearch(value) != normalizeSearch(_query);
    setState(() => _query = value);
    if (!changed) return;
    // A new search starts at the top of the results.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  /// The "More tools" tile picked last, for the info line.
  ToolFamily? _picked;

  /// Puts [family]'s [tool] (its default unless given) into the slot, or
  /// runs it when the family is an action.
  void _selectFamily(ToolFamily family, [Tool? tool]) {
    tool ??= family.defaultTool;
    setState(() => _picked = family);
    if (family.isAction) {
      // Actions run at once and leave the slot as it is.
      Handler.fromTool(tool).onSelected(context, false);
      return;
    }
    widget.onSelectTool?.call(tool);
  }

  Future<void> _chooseVariant(ToolFamily family, Rect anchor) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final variants = family.variants;
    final picked = await showMenu<int>(
      context: context,
      position: RelativeRect.fromRect(anchor, Offset.zero & overlay.size),
      items: [
        for (final (index, variant) in variants.indexed)
          PopupMenuItem(
            key: ValueKey(('amaze-library-variant', index)),
            value: index,
            child: Row(
              spacing: 12,
              children: [
                PhosphorIcon(toolVariantIcon(variant), size: 20),
                Text(toolVariantName(context, variant)),
              ],
            ),
          ),
      ],
    );
    if (picked == null || !mounted) return;
    _selectFamily(family, variants[picked]);
  }

  void _selectEntry(LibraryEntry entry) {
    if (entry.isPack) {
      setState(() => _openPack = _openPack == entry ? null : entry);
      return;
    }
    widget.onSelect(entry);
  }

  void _selectPackBrush(LibraryEntry pack, String brushId) {
    final tool = pack.createPackTool(brushId);
    if (tool == null) return;
    final onSelectTool = widget.onSelectTool;
    if (onSelectTool != null) {
      onSelectTool(tool);
    } else {
      // Without a tool callback the pack's first brush is all that fits.
      widget.onSelect(pack);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DocumentBloc, DocumentState>(
      builder: (context, state) {
        Tool? tool;
        if (state is DocumentLoadSuccess) {
          final tools = state.info.tools;
          final slots = slotToolIndices(tools);
          if (widget.slot < slots.length) tool = tools[slots[widget.slot]];
        }
        return _buildSidebar(context, tool);
      },
    );
  }

  Widget _buildSidebar(BuildContext context, Tool? tool) {
    final style = AmazeStyle.linewild(context);
    final loc = AppLocalizations.of(context);
    final current = tool == null ? null : libraryEntryOf(tool);
    final currentBrush = tool is PenTool ? tool.property.brush : null;
    final textTheme = Theme.of(context).textTheme;
    Widget heading(String text, {Key? key}) {
      return Padding(
        key: key,
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Text(
          text,
          style: textTheme.titleSmall?.copyWith(
            color: style.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }

    Widget label(String text) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
        child: Text(
          text.toUpperCase(),
          style: textTheme.labelSmall?.copyWith(
            color: style.muted,
            letterSpacing: 1.2,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    Widget grid(LibrarySection section) {
      return _LibraryGrid(
        entries: LibraryEntry.of(section),
        current: current,
        style: style,
        onSelect: _selectEntry,
      );
    }

    final currentFamily = tool == null ? null : ToolFamily.ofTool(tool);
    Widget families(List<ToolFamily> families, {Key? key}) {
      return _ToolFamilyGrid(
        key: key,
        families: families,
        current: currentFamily,
        style: style,
        onSelect: _selectFamily,
        onChooseVariant: _chooseVariant,
      );
    }

    Widget? packSheet(bool visible) {
      final pack = _openPack;
      if (pack == null || !visible) return null;
      return _PackSheet(
        key: ValueKey(('amaze-library-pack', pack.name)),
        pack: pack,
        currentBrush: current == pack ? currentBrush : null,
        style: style,
        onSelect: (id) => _selectPackBrush(pack, id),
        onClose: () => setState(() => _openPack = null),
      );
    }

    final query = normalizeSearch(_query);
    final List<Widget> content;
    if (query.isNotEmpty) {
      final entries = [
        for (final entry in LibraryEntry.values)
          if (searchMatches(entry.getLocalizedName(loc), query) ||
              searchMatches(entry.brushDefinition?.name, query))
            entry,
      ];
      // Every brush inside a pack, found by its own name.
      final packBrushes = [
        for (final pack in LibraryEntry.values)
          for (final id in pack.packBrushIds)
            if (searchMatches(brushById(id)?.name ?? id, query)) (pack, id),
      ];
      final found = [
        if (widget.onSelectTool != null)
          for (final family in ToolFamily.values)
            if (family.matches(loc, query)) family,
      ];
      content = [
        if (entries.isNotEmpty) ...[
          label(loc.myBrushes),
          _LibraryGrid(
            entries: entries,
            current: current,
            style: style,
            onSelect: _selectEntry,
          ),
        ],
        ?packSheet(entries.contains(_openPack)),
        if (packBrushes.isNotEmpty) ...[
          label(loc.amazeInBrushPacks),
          GridView.count(
            key: const ValueKey('amaze-library-pack-results'),
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 0.8,
            children: [
              for (final (pack, id) in packBrushes)
                _PackBrushTile(
                  brushId: id,
                  selected: current == pack && id == currentBrush,
                  style: style,
                  onSelect: (id) => _selectPackBrush(pack, id),
                ),
            ],
          ),
        ],
        if (found.isNotEmpty) ...[
          label(loc.amazeMoreTools),
          families(found, key: const ValueKey('amaze-library-more-tools')),
        ],
        if (entries.isEmpty && packBrushes.isEmpty && found.isEmpty)
          Padding(
            key: const ValueKey('amaze-library-no-results'),
            padding: const EdgeInsets.all(24),
            child: Text(
              loc.amazeNoResults,
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(color: style.muted),
            ),
          ),
      ];
    } else {
      content = [
        heading(loc.myBrushes),
        label(loc.basics),
        grid(LibrarySection.basics),
        label(loc.tools),
        grid(LibrarySection.tools),
        if (widget.onSelectTool != null) ...[
          heading(
            loc.amazeMoreTools,
            key: const ValueKey('amaze-library-more-tools-heading'),
          ),
          Column(
            key: const ValueKey('amaze-library-more-tools'),
            crossAxisAlignment: .stretch,
            children: [
              for (final group in ToolGroup.values) ...[
                label(_groupName(loc, group)),
                families(
                  ToolFamily.of(group),
                  key: ValueKey(('amaze-library-group', group.name)),
                ),
              ],
            ],
          ),
        ],
        const SizedBox(height: 12),
        _MarketHeader(
          open: _marketOpen,
          style: style,
          onTap: () => setState(() => _marketOpen = !_marketOpen),
        ),
        if (_marketOpen) grid(LibrarySection.market),
        ?packSheet(_marketOpen),
      ];
    }
    final infoFamily = _picked ?? currentFamily;

    return LinewildGlassPanel(
      key: const ValueKey('amaze-brush-library'),
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          children: [
            _LibraryHeader(
              stripHeight: libraryStripHeight(constraints.maxHeight),
              tool: tool,
              entry: current,
              family: currentFamily,
              info:
                  infoFamily?.getLocalizedInfo(loc) ??
                  current?.getLocalizedInfo(loc),
              slot: widget.slot,
              style: style,
              onClose: widget.onClose,
              onSlotOptions: tool == null ? null : widget.onSlotOptions,
            ),
            Divider(height: 1, color: style.outline),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: LwTextField(
                key: const ValueKey('amaze-library-search'),
                controller: _search,
                onChanged: _onQueryChanged,
                search: true,
                hint: loc.amazeSearchTools,
                clearTooltip: loc.amazeClearSearch,
              ),
            ),
            Expanded(
              child: ListView(
                key: const ValueKey('amaze-library-scroll'),
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                children: content,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _groupName(AppLocalizations loc, ToolGroup group) => switch (group) {
  ToolGroup.drawEdit => loc.amazeGroupDrawEdit,
  ToolGroup.objects => loc.amazeGroupObjects,
  ToolGroup.precision => loc.amazeGroupPrecision,
  ToolGroup.present => loc.amazeGroupPresent,
};

class _LibraryHeader extends StatelessWidget {
  const _LibraryHeader({
    this.stripHeight = kLibraryStripHeight,
    required this.tool,
    required this.entry,
    this.family,
    this.info,
    required this.slot,
    required this.style,
    required this.onClose,
    this.onSlotOptions,
  });

  final Tool? tool;
  final LibraryEntry? entry;

  /// The "More tools" family of [tool], which names it.
  final ToolFamily? family;

  /// What the picked tile does, in one sentence.
  final String? info;
  final int slot;
  final AmazeStyle style;
  final VoidCallback onClose;
  final VoidCallback? onSlotOptions;

  /// Height of the preview strip (see [libraryStripHeight]).
  final double stripHeight;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final tool = this.tool;
    final family = this.family;
    final String name;
    if (tool == null) {
      name = loc.emptySlot;
    } else if (tool.name.trim().isEmpty && family != null) {
      name = family.getSlotName(loc);
    } else {
      name = tool.getDisplay(context);
    }
    final info = this.info;
    // The slot's own brush, so a pack shows the brush that was picked.
    final brush = tool is PenTool
        ? brushById(tool.property.brush, tool.property.brushVersion) ??
              entry?.brushDefinition
        : entry?.brushDefinition;
    final glyph = entry?.glyph;
    // The strip sits on a light checkerboard in either theme.
    const ink = Color(0xFF262626);
    const accent = LwColors.greenDeep;
    final Widget preview;
    final toolKind = tool == null ? null : toolPreviewKind(tool);
    if (brush != null) {
      final pen = tool is PenTool ? tool.property : null;
      preview = BrushStripPreview(
        brush,
        color: pen?.paint.previewColor.toColor() ?? ink,
        strokeWidth: pen?.strokeWidth ?? brushPreviewWidth(brush),
      );
    } else if (tool is PenTool) {
      // Classic pens and Fill draw with the classic engine.
      final property = tool.property;
      preview = CachedPreview(
        cacheKey: ('pen', jsonEncode(property.toJson())),
        painter: (canvas, size, pixelRatio) => paintPenStrip(
          canvas,
          size,
          property,
          closed: property.fillPaint.previewColor.a > 0,
          pixelRatio: pixelRatio,
        ),
      );
    } else if (toolKind != null) {
      preview = ToolStripPreview(toolKind, ink: ink, accent: accent);
    } else if (glyph != null && glyph.isBrush) {
      preview = AmazeBrushPreview(glyph, color: ink);
    } else if (tool != null) {
      preview = Center(
        child: AmazeIcon(amazeToolIcon(tool), size: 36, color: ink),
      );
    } else {
      preview = const Center(
        child: PhosphorIcon(
          PhosphorIconsLight.plus,
          size: 32,
          color: Color(0xFF8A8A8A),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Column(
        mainAxisSize: .min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: .start,
                  mainAxisSize: .min,
                  children: [
                    Text(
                      loc.brushLibrary,
                      style: textTheme.labelMedium?.copyWith(
                        color: style.muted,
                      ),
                    ),
                    Text(
                      name,
                      key: const ValueKey('amaze-library-name'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(
                        color: style.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (info != null)
                      Text(
                        info,
                        key: const ValueKey('amaze-library-info'),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall?.copyWith(
                          color: style.muted,
                          height: 1.2,
                        ),
                      )
                    else
                      Text(
                        loc.toolSlot(slot + 1),
                        style: textTheme.labelSmall?.copyWith(
                          color: style.muted,
                        ),
                      ),
                  ],
                ),
              ),
              if (tool != null)
                IconButton(
                  key: const ValueKey('amaze-library-explain'),
                  tooltip: loc.amazeAbout,
                  onPressed: () => showLwDialog<void>(
                    context: context,
                    builder: (context) => LwDialog(
                      title: name,
                      onClose: () => Navigator.of(context).pop(),
                      content: Text(
                        libraryExplanation(
                          loc,
                          entry: entry,
                          family: family ?? ToolFamily.ofTool(tool),
                        ),
                        key: const ValueKey('amaze-library-explanation'),
                        style: const TextStyle(height: 1.5),
                      ),
                    ),
                  ),
                  icon: PhosphorIcon(
                    PhosphorIconsLight.info,
                    color: style.onSurface,
                  ),
                ),
              if (onSlotOptions != null)
                IconButton(
                  key: const ValueKey('amaze-library-slot-menu'),
                  tooltip: loc.slotOptions,
                  onPressed: onSlotOptions,
                  icon: AmazeIcon(
                    AmazeIcons.slotOptions,
                    color: style.onSurface,
                  ),
                ),
              IconButton(
                key: const ValueKey('amaze-library-close'),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: onClose,
                icon: PhosphorIcon(
                  PhosphorIconsLight.x,
                  color: style.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ClipRRect(
              key: const ValueKey('amaze-library-preview'),
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: stripHeight,
                width: double.infinity,
                child: CustomPaint(
                  painter: const CheckerboardPainter(),
                  // A test pad per selection: a new selection clears it.
                  child: LibraryTestPad(
                    key: ValueKey((
                      'amaze-library-pad',
                      slot,
                      entry?.name,
                      family?.name,
                      tool?.runtimeType,
                      brush?.id,
                    )),
                    tool: tool,
                    entry: entry,
                    sample: preview,
                    mask: brush?.mask ?? false,
                    ink: ink,
                    onPickColor: (color) =>
                        context.read<SettingsCubit>().addRecentColors(color),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MarketHeader extends StatelessWidget {
  const _MarketHeader({
    required this.open,
    required this.style,
    required this.onTap,
  });

  final bool open;
  final AmazeStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Material(
      key: const ValueKey('amaze-library-market'),
      color: style.surfaceVariant,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            spacing: 10,
            children: [
              PhosphorIcon(PhosphorIconsLight.storefront, color: style.accent),
              Expanded(
                child: Text(
                  loc.brushMarket,
                  style: textTheme.titleSmall?.copyWith(
                    color: style.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              PhosphorIcon(
                open
                    ? PhosphorIconsLight.caretUp
                    : PhosphorIconsLight.caretDown,
                size: 18,
                color: style.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LibraryGrid extends StatelessWidget {
  const _LibraryGrid({
    required this.entries,
    required this.current,
    required this.style,
    required this.onSelect,
  });

  final List<LibraryEntry> entries;
  final LibraryEntry? current;
  final AmazeStyle style;
  final ValueChanged<LibraryEntry> onSelect;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 0.8,
      children: [
        for (final entry in entries)
          _LibraryTile(
            entry: entry,
            selected: entry == current,
            style: style,
            onSelect: onSelect,
          ),
      ],
    );
  }
}

/// "More tools" families as tiles in the library's style. A long press
/// on a family with subtypes opens its subtype chooser.
class _ToolFamilyGrid extends StatelessWidget {
  const _ToolFamilyGrid({
    super.key,
    required this.families,
    required this.current,
    required this.style,
    required this.onSelect,
    required this.onChooseVariant,
  });

  final List<ToolFamily> families;
  final ToolFamily? current;
  final AmazeStyle style;
  final void Function(ToolFamily family) onSelect;
  final void Function(ToolFamily family, Rect anchor) onChooseVariant;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 0.8,
      children: [
        for (final family in families)
          _ToolFamilyTile(
            family: family,
            selected: family == current && !family.isAction,
            style: style,
            onSelect: onSelect,
            onChooseVariant: onChooseVariant,
          ),
      ],
    );
  }
}

class _ToolFamilyTile extends StatelessWidget {
  const _ToolFamilyTile({
    required this.family,
    required this.selected,
    required this.style,
    required this.onSelect,
    required this.onChooseVariant,
  });

  final ToolFamily family;
  final bool selected;
  final AmazeStyle style;
  final void Function(ToolFamily family) onSelect;
  final void Function(ToolFamily family, Rect anchor) onChooseVariant;

  void _chooseVariant(BuildContext context) {
    final box = context.findRenderObject() as RenderBox;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    onChooseVariant(family, topLeft & box.size);
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final foreground = selected ? style.onAccent : style.onSurface;
    final name = family.getLocalizedName(loc);
    return Semantics(
      button: true,
      selected: selected,
      label: name,
      child: Material(
        key: ValueKey(('amaze-library-tool', family.name)),
        color: selected ? style.accent : style.surfaceVariant,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => onSelect(family),
          onLongPress: family.hasVariants
              ? () => _chooseVariant(context)
              : null,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
                child: Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: AmazeIcon(
                          family.icon,
                          size: 30,
                          color: foreground,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      name,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        color: foreground,
                        height: 1.15,
                      ),
                    ),
                  ],
                ),
              ),
              if (family.isAction)
                Positioned(
                  top: 4,
                  right: 4,
                  child: Container(
                    key: ValueKey(('amaze-library-action', family.name)),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: style.outline,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      loc.amazeActionBadge,
                      style: textTheme.labelSmall?.copyWith(
                        color: style.muted,
                        fontSize: 9,
                      ),
                    ),
                  ),
                ),
              if (family.hasVariants)
                Positioned(
                  top: 6,
                  right: 8,
                  child: PhosphorIcon(
                    PhosphorIconsLight.caretDown,
                    size: 10,
                    color: style.muted,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LibraryTile extends StatelessWidget {
  const _LibraryTile({
    required this.entry,
    required this.selected,
    required this.style,
    required this.onSelect,
  });

  final LibraryEntry entry;
  final bool selected;
  final AmazeStyle style;
  final ValueChanged<LibraryEntry> onSelect;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final name = entry.getLocalizedName(loc);
    final foreground = selected ? style.onAccent : style.onSurface;
    final glyph = entry.glyph;
    final Widget icon;
    final brush = entry.brushDefinition;
    if (brush != null && !brush.mask) {
      // Brushes draw their preview stroke with their own engine.
      icon = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: BrushEnginePreview(brush, color: foreground),
      );
    } else if (glyph != null && (glyph.isBrush || glyph.isPack)) {
      // Brushes show a long stroke so their character reads at a glance.
      icon = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: AmazeBrushPreview(glyph, color: foreground),
      );
    } else if (glyph != null) {
      icon = Center(child: AmazeGlyphIcon(glyph, size: 34, color: foreground));
    } else {
      icon = Center(child: AmazeIcon(entry.icon, size: 30, color: foreground));
    }
    final tile = Material(
      key: ValueKey(('amaze-library-item', entry.name)),
      color: selected ? style.accent : style.surfaceVariant,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => onSelect(entry),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
          child: Column(
            children: [
              Expanded(child: icon),
              const SizedBox(height: 4),
              Text(
                name,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelSmall?.copyWith(
                  color: foreground,
                  height: 1.15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: name,
      child: tile,
    );
  }
}

/// The brushes of a market pack, drawn by their engine.
class _PackSheet extends StatelessWidget {
  const _PackSheet({
    super.key,
    required this.pack,
    required this.currentBrush,
    required this.style,
    required this.onSelect,
    required this.onClose,
  });

  final LibraryEntry pack;
  final String? currentBrush;
  final AmazeStyle style;
  final ValueChanged<String> onSelect;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(10, 4, 4, 10),
      decoration: BoxDecoration(
        border: Border.all(color: style.outline),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  pack.getLocalizedName(loc),
                  style: textTheme.titleSmall?.copyWith(
                    color: style.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: onClose,
                icon: PhosphorIcon(
                  PhosphorIconsLight.x,
                  size: 18,
                  color: style.muted,
                ),
              ),
            ],
          ),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.only(right: 6),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 0.8,
            children: [
              for (final id in pack.packBrushIds)
                _PackBrushTile(
                  brushId: id,
                  selected: id == currentBrush,
                  style: style,
                  onSelect: onSelect,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PackBrushTile extends StatelessWidget {
  const _PackBrushTile({
    required this.brushId,
    required this.selected,
    required this.style,
    required this.onSelect,
  });

  final String brushId;
  final bool selected;
  final AmazeStyle style;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final definition = brushById(brushId);
    final name = definition?.name ?? brushId;
    final foreground = selected ? style.onAccent : style.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      label: name,
      child: Material(
        key: ValueKey(('amaze-library-pack-brush', brushId)),
        color: selected ? style.accent : style.surfaceVariant,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => onSelect(brushId),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
            child: Column(
              children: [
                Expanded(
                  child: definition == null
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          child: BrushEnginePreview(
                            definition,
                            color: foreground,
                          ),
                        ),
                ),
                const SizedBox(height: 4),
                Text(
                  name,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelSmall?.copyWith(
                    color: foreground,
                    height: 1.15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
