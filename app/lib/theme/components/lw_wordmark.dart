import 'package:material_ui/material_ui.dart';

import '../linewild_tokens.dart';

/// The Linewild wordmark: the icon, "Linewild" in Space Grotesk 600 in
/// near-white, then a small green dot.
class LwWordmark extends StatelessWidget {
  const LwWordmark({super.key, this.size = 22, this.showIcon = true});

  /// Font size of the name; the icon and dot scale with it.
  final double size;
  final bool showIcon;

  static const iconAsset = 'images/linewild_icon_1024.png';

  @override
  Widget build(BuildContext context) {
    final palette = LwPalette.of(context);
    final iconSize = size * 1.38;
    final dot = (size * 0.24).roundToDouble().clamp(4.0, 10.0);
    return Semantics(
      label: 'Linewild',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (showIcon) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(iconSize * 0.23),
              child: Image.asset(
                iconAsset,
                width: iconSize,
                height: iconSize,
                filterQuality: FilterQuality.medium,
              ),
            ),
            SizedBox(width: size * 0.45),
          ],
          Flexible(
            child: Text(
              'Linewild',
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.fade,
              style: TextStyle(
                fontFamily: LwType.display,
                fontWeight: FontWeight.w600,
                fontSize: size,
                letterSpacing: -0.01 * size,
                color: palette.text,
                height: 1,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(left: size * 0.08, top: size * 0.5),
            child: Container(
              width: dot,
              height: dot,
              decoration: BoxDecoration(
                color: palette.accent,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
