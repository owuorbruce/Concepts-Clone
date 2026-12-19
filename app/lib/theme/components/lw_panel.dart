import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../linewild_tokens.dart';
import 'lw_effects.dart';

/// A raised surface with a hairline border.
///
/// [glass] blurs what is behind it. Only three surfaces may use glass: the
/// editor sidebar, the Brush Library panel and the Objects panel (a test
/// enforces this). With "Reduce effects" on, glass falls back to the opaque
/// raised color.
class LwPanel extends StatelessWidget {
  const LwPanel({
    super.key,
    required this.child,
    this.glass = false,
    this.radius = LwRadii.panel,
    this.padding,
    this.color,
    this.border = true,
  });

  final Widget child;
  final bool glass;
  final double radius;
  final EdgeInsetsGeometry? padding;

  /// Overrides the surface color (defaults to the raised panel color).
  final Color? color;
  final bool border;

  /// Blur strength of glass panels, at most [LwSizes.maxBlur].
  static const blurSigma = LwSizes.maxBlur;

  @override
  Widget build(BuildContext context) {
    final palette = LwPalette.of(context);
    final shape = BorderRadius.circular(radius);
    Widget surface(Color fill) => DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: shape,
        border: border ? Border.all(color: palette.hairline) : null,
      ),
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );
    if (!glass) return surface(color ?? palette.panel);
    return ValueListenableBuilder<bool>(
      valueListenable: LwEffects.reduce,
      builder: (context, reduce, _) {
        if (reduce) return surface(color ?? palette.raised);
        return ClipRRect(
          borderRadius: shape,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
            child: surface(color ?? palette.panel),
          ),
        );
      },
    );
  }
}
