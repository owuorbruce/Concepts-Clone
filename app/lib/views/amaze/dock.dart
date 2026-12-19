import 'package:butterfly/bloc/document_bloc.dart';
import 'package:butterfly/cubits/editor_controller.dart';
import 'package:butterfly/cubits/transform.dart';
import 'package:butterfly/src/generated/i18n/app_localizations.dart';
import 'package:butterfly/theme/components/components.dart';
import 'package:butterfly/views/navigator/view.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import 'icons.dart';

/// Vertical dock on the edge of the aMaze editor.
///
/// It opens the document navigator pages (layers, pages, areas and more) and
/// turns the tool options, zoom controls and full tool bar on and off. On
/// large screens the navigator opens as a side panel next to the dock;
/// otherwise it opens as a dialog.
class AmazeDock extends StatefulWidget {
  const AmazeDock({
    super.key,
    required this.large,
    required this.editable,
    required this.showAllTools,
    required this.onToggleAllTools,
    required this.showToolOptions,
    required this.onToggleToolOptions,
    required this.showZoom,
    required this.onToggleZoom,
    this.showObjects = false,
    this.onToggleObjects,
  });

  final bool large;
  final bool editable;
  final bool showAllTools;
  final VoidCallback onToggleAllTools;
  final bool showToolOptions;
  final VoidCallback onToggleToolOptions;
  final bool showZoom;
  final VoidCallback onToggleZoom;

  /// Whether the object library is open.
  final bool showObjects;

  /// Opens or closes the object library. Without it there is no button.
  final VoidCallback? onToggleObjects;

  @override
  State<AmazeDock> createState() => _AmazeDockState();
}

class _AmazeDockState extends State<AmazeDock> {
  /// Icons only by default; the handle shows labels.
  bool _labels = false;

  bool get large => widget.large;
  bool get editable => widget.editable;
  bool get showAllTools => widget.showAllTools;
  VoidCallback get onToggleAllTools => widget.onToggleAllTools;
  bool get showToolOptions => widget.showToolOptions;
  VoidCallback get onToggleToolOptions => widget.onToggleToolOptions;
  bool get showZoom => widget.showZoom;
  VoidCallback get onToggleZoom => widget.onToggleZoom;
  bool get showObjects => widget.showObjects;
  VoidCallback? get onToggleObjects => widget.onToggleObjects;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final labels = _labels;
    final embedded = context.select<DocumentSaveCubit, bool>(
      (cubit) => cubit.state.embedding != null,
    );
    // Put the everyday drawing destinations first. Layers should not be
    // buried beneath Waypoints and Areas on a tablet drawing workspace.
    final pages = <NavigatorPage>[
      NavigatorPage.layers,
      NavigatorPage.pages,
      NavigatorPage.areas,
      NavigatorPage.waypoints,
      NavigatorPage.components,
      NavigatorPage.files,
    ].where((page) => !embedded || page != NavigatorPage.files).toList();
    return BlocBuilder<EditorViewCubit, EditorViewState>(
      buildWhen: (previous, current) =>
          previous.navigatorEnabled != current.navigatorEnabled ||
          previous.navigatorPage != current.navigatorPage,
      builder: (context, viewState) {
        final open = large && viewState.navigatorEnabled;
        // The pages, up to four panel toggles and the labels toggle.
        final buttons =
            pages.length +
            (editable ? 2 : 0) +
            1 +
            (onToggleObjects != null ? 1 : 0) +
            1;
        // Slim dark glass (one of the three surfaces allowed to blur).
        return LayoutBuilder(
          builder: (context, constraints) {
            // On short screens (a phone on its side) the buttons and gaps
            // shrink to the sizes they had before Linewild, so every button
            // stays in view instead of behind a scroll.
            final compact =
                constraints.maxHeight < dockHeight(buttons, compact: false);
            return LwPanel(
              glass: true,
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  vertical: compact ? 4 : LwSpace.s + 2,
                  horizontal: compact ? 4 : LwSpace.s,
                ),
                child: Column(
                  mainAxisSize: .min,
                  crossAxisAlignment: labels ? .stretch : .center,
                  spacing: compact ? 2 : LwSpace.s,
                  children: [
                    for (final page in pages)
                      _DockButton(
                        labels: labels,
                        compact: compact,
                        key: ValueKey(('amaze-dock', page.name)),
                        icon: _pageIcon(page),
                        tooltip: page.getLocalizedName(context),
                        selected: open && viewState.navigatorPage == page,
                        onPressed: () => _openPage(context, page, viewState),
                      ),
                    const _DockDivider(),
                    if (editable)
                      _DockButton(
                        labels: labels,
                        compact: compact,
                        key: const ValueKey('amaze-dock-tool-options'),
                        icon: AmazeIcons.toolOptions,
                        tooltip: loc.toolOptions,
                        selected: showToolOptions,
                        onPressed: onToggleToolOptions,
                      ),
                    _DockButton(
                      labels: labels,
                      compact: compact,
                      key: const ValueKey('amaze-dock-zoom'),
                      icon: AmazeIcons.zoom,
                      tooltip: loc.zoomControls,
                      selected: showZoom,
                      onPressed: onToggleZoom,
                    ),
                    if (editable)
                      _DockButton(
                        labels: labels,
                        compact: compact,
                        key: const ValueKey('amaze-dock-all-tools'),
                        icon: AmazeIcons.toolCatalog,
                        tooltip: loc.allTools,
                        selected: showAllTools,
                        onPressed: onToggleAllTools,
                      ),
                    if (onToggleObjects != null)
                      _DockButton(
                        labels: labels,
                        compact: compact,
                        key: const ValueKey('amaze-dock-objects'),
                        icon: const PhosphorAmazeIcon(
                          PhosphorIconsLight.shapes,
                          PhosphorIconsFill.shapes,
                        ),
                        tooltip: loc.amazeObjects,
                        selected: showObjects,
                        onPressed: onToggleObjects!,
                      ),
                    const _DockDivider(),
                    _DockButton(
                      key: const ValueKey('amaze-dock-labels'),
                      labels: labels,
                      compact: compact,
                      icon: PhosphorAmazeIcon(
                        labels
                            ? PhosphorIconsLight.caretLeft
                            : PhosphorIconsLight.caretRight,
                        labels
                            ? PhosphorIconsFill.caretLeft
                            : PhosphorIconsFill.caretRight,
                      ),
                      tooltip: labels
                          ? loc.amazeHideLabels
                          : loc.amazeShowLabels,
                      selected: false,
                      onPressed: () => setState(() => _labels = !_labels),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _openPage(
    BuildContext context,
    NavigatorPage page,
    EditorViewState viewState,
  ) {
    final cubit = context.read<EditorViewCubit>();
    if (large) {
      final isOpen =
          viewState.navigatorEnabled && viewState.navigatorPage == page;
      cubit.setNavigator(page: page, enabled: !isOpen);
      return;
    }
    cubit.setNavigator(page: page);
    showAmazeNavigatorDialog(context);
  }
}

AmazeIconData _pageIcon(NavigatorPage page) {
  if (page == NavigatorPage.layers) return AmazeIcons.layers;
  return PhosphorAmazeIcon(page.icon(), page.icon(filled: true));
}

/// Opens the document navigator as a dialog with the editor's state.
void showAmazeNavigatorDialog(BuildContext context) {
  final controller = context.read<EditorController>();
  final bloc = context.read<DocumentBloc>();
  final transformCubit = context.read<TransformCubit>();
  final sessionCubit = controller.editorSessionCubit;
  showDialog(
    context: context,
    builder: (context) => MultiBlocProvider(
      providers: [
        BlocProvider.value(value: bloc),
        BlocProvider.value(value: transformCubit),
        if (sessionCubit != null) BlocProvider.value(value: sessionCubit),
        BlocProvider.value(value: controller.rendererCubit),
        BlocProvider.value(value: controller.toolCubit),
        BlocProvider.value(value: controller.inputCubit),
        BlocProvider.value(value: controller.saveCubit),
        BlocProvider.value(value: controller.viewCubit),
      ],
      child: RepositoryProvider.value(
        value: controller,
        child: const DocumentNavigator(asDialog: true),
      ),
    ),
  );
}

/// Side panel that shows the document navigator on large screens.
class AmazeNavigatorPanel extends StatelessWidget {
  const AmazeNavigatorPanel({super.key, this.width = 340});

  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('amaze-navigator-panel'),
      width: width,
      child: const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: LwPanel(
          child: ClipRRect(
            borderRadius: BorderRadius.all(Radius.circular(LwRadii.panel)),
            child: Material(
              type: MaterialType.transparency,
              child: DocumentNavigator(),
            ),
          ),
        ),
      ),
    );
  }
}

/// Button size of the sidebar on short screens.
const kDockCompactButton = 40.0;

/// Height the editor sidebar needs for [buttons] buttons and its two
/// dividers, with or without [compact] sizes.
@visibleForTesting
double dockHeight(int buttons, {required bool compact}) {
  final button = compact ? kDockCompactButton : LwSizes.target;
  final gap = compact ? 2.0 : LwSpace.s;
  final padding = compact ? 4.0 : LwSpace.s + 2;
  const dividers = 2;
  // Two hairline borders, the padding, the buttons, the dividers and a gap
  // between every two children.
  return 2 +
      2 * padding +
      buttons * button +
      dividers * 1 +
      (buttons + dividers - 1) * gap;
}

class _DockDivider extends StatelessWidget {
  const _DockDivider();

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 28,
      height: 1,
      color: LwPalette.of(context).hairline,
    ),
  );
}

/// A 44 px sidebar button: green icon and bar when active, gray otherwise;
/// with [labels] its name shows beside the icon.
class _DockButton extends StatelessWidget {
  const _DockButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onPressed,
    this.labels = false,
    this.compact = false,
  });

  final AmazeIconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onPressed;
  final bool labels;

  /// 40 px instead of 44 px, for short screens (see [dockHeight]).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final button = LwIconButton(
      size: compact ? kDockCompactButton : LwSizes.target,
      tooltip: labels ? null : tooltip,
      active: selected,
      activeBar: true,
      onPressed: onPressed,
      icon: AmazeIcon(icon, filled: selected),
    );
    if (!labels) return button;
    final palette = LwPalette.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onPressed,
      child: Row(
        mainAxisSize: .min,
        children: [
          ExcludeSemantics(child: button),
          const SizedBox(width: LwSpace.s),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: LwSpace.m),
            child: Text(
              tooltip,
              style: TextStyle(
                fontSize: LwType.label,
                color: selected ? palette.text : palette.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
