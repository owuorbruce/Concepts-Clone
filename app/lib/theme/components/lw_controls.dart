import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../linewild_tokens.dart';

enum LwButtonKind { primary, secondary, quiet }

/// A text button: primary (green), secondary (raised with hairline) or quiet.
class LwButton extends StatelessWidget {
  const LwButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = LwButtonKind.secondary,
    this.icon,
  });

  const LwButton.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  }) : kind = LwButtonKind.primary;

  const LwButton.quiet({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  }) : kind = LwButtonKind.quiet;

  final String label;
  final VoidCallback? onPressed;
  final LwButtonKind kind;
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    final text = Text(label);
    return switch (kind) {
      LwButtonKind.primary =>
        icon == null
            ? FilledButton(onPressed: onPressed, child: text)
            : FilledButton.icon(onPressed: onPressed, icon: icon!, label: text),
      LwButtonKind.secondary =>
        icon == null
            ? OutlinedButton(onPressed: onPressed, child: text)
            : OutlinedButton.icon(
                onPressed: onPressed,
                icon: icon!,
                label: text,
              ),
      LwButtonKind.quiet =>
        icon == null
            ? TextButton(onPressed: onPressed, child: text)
            : TextButton.icon(onPressed: onPressed, icon: icon!, label: text),
    };
  }
}

/// A 44 px icon button; green with a wash when [active].
class LwIconButton extends StatelessWidget {
  const LwIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.active = false,
    this.activeBar = false,
    this.onLongPress,
    this.size = LwSizes.target,
  });

  final Widget icon;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final String? tooltip;
  final bool active;

  /// Shows the 3 px green bar on the leading edge while [active] (sidebar).
  final bool activeBar;
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = LwPalette.of(context);
    final color = onPressed == null && onLongPress == null
        ? palette.textDisabled
        : active
        ? palette.accent
        : palette.textSecondary;
    Widget button = AnimatedContainer(
      duration: LwMotion.state,
      curve: LwMotion.curve,
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: active ? palette.accentWash : null,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onPressed,
          onLongPress: onLongPress,
          child: Center(
            child: IconTheme.merge(
              data: IconThemeData(color: color, size: LwSizes.icon),
              child: icon,
            ),
          ),
        ),
      ),
    );
    if (activeBar) {
      button = Stack(
        clipBehavior: Clip.none,
        children: [
          button,
          if (active)
            PositionedDirectional(
              start: -LwSpace.s,
              top: (size - 24) / 2,
              child: Container(
                width: LwSizes.activeBar,
                height: 24,
                decoration: BoxDecoration(
                  color: palette.accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
        ],
      );
    }
    button = Semantics(
      button: true,
      selected: active,
      label: tooltip,
      child: button,
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

/// A choice chip: green border and wash when [selected].
class LwChip extends StatelessWidget {
  const LwChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.avatar,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final Widget? avatar;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    label: Text(label),
    selected: selected,
    onSelected: onSelected,
    avatar: avatar,
    showCheckmark: false,
  );
}

/// A switch with the Linewild track and thumb.
class LwSwitch extends StatelessWidget {
  const LwSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) =>
      Switch(value: value, onChanged: onChanged);
}

/// A slider with a green active track.
class LwSlider extends StatelessWidget {
  const LwSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.label,
    this.onChangeEnd,
  });

  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String? label;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;

  @override
  Widget build(BuildContext context) => Slider(
    value: value.clamp(min, max),
    min: min,
    max: max,
    divisions: divisions,
    label: label,
    onChanged: onChanged,
    onChangeEnd: onChangeEnd,
  );
}

/// A text field on the surface color with a hairline border and a green
/// focus ring. [search] adds the search icon.
class LwTextField extends StatelessWidget {
  const LwTextField({
    super.key,
    this.controller,
    this.hint,
    this.label,
    this.onChanged,
    this.onSubmitted,
    this.search = false,
    this.autofocus = false,
    this.focusNode,
    this.clearTooltip,
  });

  /// With a [controller], an X button that clears the field shows while it
  /// has text; this is its tooltip. Without it there is no X button.
  final String? clearTooltip;

  final TextEditingController? controller;
  final String? hint;
  final String? label;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool search;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final controller = this.controller;
    final clearTooltip = this.clearTooltip;
    Widget field(Widget? suffix) => TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textInputAction: search ? TextInputAction.search : null,
      decoration: InputDecoration(
        hintText: hint,
        labelText: label,
        isDense: true,
        prefixIcon: search
            ? const PhosphorIcon(PhosphorIconsLight.magnifyingGlass, size: 20)
            : null,
        suffixIcon: suffix,
      ),
    );
    if (controller == null || clearTooltip == null) return field(null);
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) => field(
        value.text.isEmpty
            ? null
            : IconButton(
                key: const ValueKey('lw-text-field-clear'),
                tooltip: clearTooltip,
                onPressed: () {
                  controller.clear();
                  onChanged?.call('');
                },
                icon: const PhosphorIcon(PhosphorIconsLight.x, size: 18),
              ),
      ),
    );
  }
}
