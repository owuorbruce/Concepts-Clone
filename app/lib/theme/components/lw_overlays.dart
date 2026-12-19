import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../linewild_tokens.dart';

/// A dialog on the raised surface: Space Grotesk title, optional close
/// button, plain content and actions on the right.
class LwDialog extends StatelessWidget {
  const LwDialog({
    super.key,
    this.title,
    required this.content,
    this.actions = const [],
    this.onClose,
    this.width = 480,
    this.scrollable = true,
  });

  final String? title;
  final Widget content;
  final List<Widget> actions;

  /// Shows a close button in the header when set.
  final VoidCallback? onClose;
  final double width;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final palette = LwPalette.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Dialog(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: Padding(
          padding: const EdgeInsets.all(LwSpace.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null || onClose != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: LwSpace.l),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title ?? '',
                          style: textTheme.headlineSmall,
                        ),
                      ),
                      if (onClose != null)
                        IconButton(
                          icon: const PhosphorIcon(PhosphorIconsLight.x),
                          color: palette.textSecondary,
                          tooltip: MaterialLocalizations.of(context)
                              .closeButtonTooltip,
                          onPressed: onClose,
                        ),
                    ],
                  ),
                ),
              Flexible(
                child: DefaultTextStyle.merge(
                  style: textTheme.bodyMedium,
                  child: scrollable
                      ? SingleChildScrollView(child: content)
                      : content,
                ),
              ),
              if (actions.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: LwSpace.xl),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: LwSpace.s,
                    runSpacing: LwSpace.s,
                    children: actions,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows [builder] in an [LwDialog]-styled route.
Future<T?> showLwDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) => showDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  builder: builder,
);

/// A bottom sheet on the raised surface with a drag handle.
Future<T?> showLwSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: isScrollControlled,
  showDragHandle: true,
  builder: builder,
);

/// One entry of an [LwMenu].
class LwMenuItem {
  const LwMenuItem({
    required this.label,
    required this.onPressed,
    this.icon,
    this.danger = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget? icon;
  final bool danger;
}

/// A menu on the raised surface, anchored to the widget [builder] returns.
class LwMenu extends StatelessWidget {
  const LwMenu({super.key, required this.items, required this.builder});

  final List<LwMenuItem> items;
  final Widget Function(BuildContext context, MenuController controller)
  builder;

  @override
  Widget build(BuildContext context) {
    final palette = LwPalette.of(context);
    return MenuAnchor(
      menuChildren: [
        for (final item in items)
          MenuItemButton(
            leadingIcon: item.icon,
            onPressed: item.onPressed,
            style: item.danger
                ? ButtonStyle(
                    foregroundColor: WidgetStatePropertyAll(palette.danger),
                    iconColor: WidgetStatePropertyAll(palette.danger),
                  )
                : null,
            child: Text(item.label),
          ),
      ],
      builder: (context, controller, _) => builder(context, controller),
    );
  }
}
