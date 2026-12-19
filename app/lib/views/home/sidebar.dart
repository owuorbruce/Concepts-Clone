part of 'page.dart';

/// The home sidebar: the wordmark, the library sections and Settings.
class _HomeSidebar extends StatelessWidget {
  const _HomeSidebar({required this.section, required this.onSelect});

  final _HomeSection section;
  final ValueChanged<_HomeSection> onSelect;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final palette = LwPalette.of(context);
    Widget item(
      _HomeSection value,
      IconData icon,
      IconData selectedIcon,
      String label,
    ) {
      final active = section == value;
      return _SidebarItem(
        key: ValueKey(('linewild-home-section', value.name)),
        icon: active ? selectedIcon : icon,
        label: label,
        active: active,
        onTap: () => onSelect(value),
      );
    }

    return Container(
      width: 248,
      decoration: BoxDecoration(
        color: palette.surface,
        border: BorderDirectional(end: BorderSide(color: palette.hairline)),
      ),
      padding: const EdgeInsets.symmetric(
        vertical: LwSpace.xl + 4,
        horizontal: LwSpace.l,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: LwWordmark(),
            ),
          ),
          const SizedBox(height: LwSpace.xl + 4),
          item(
            _HomeSection.drawings,
            PhosphorIconsLight.house,
            PhosphorIconsFill.house,
            loc.linewildAllDrawings,
          ),
          item(
            _HomeSection.folders,
            PhosphorIconsLight.folder,
            PhosphorIconsFill.folder,
            loc.linewildFolders,
          ),
          item(
            _HomeSection.templates,
            PhosphorIconsLight.squaresFour,
            PhosphorIconsFill.squaresFour,
            loc.templates,
          ),
          item(
            _HomeSection.deleted,
            PhosphorIconsLight.trash,
            PhosphorIconsFill.trash,
            loc.linewildRecentlyDeleted,
          ),
          const Spacer(),
          _SidebarItem(
            key: const ValueKey('linewild-home-settings'),
            icon: PhosphorIconsLight.gear,
            label: loc.settings,
            active: false,
            onTap: () => openSettings(context),
          ),
        ],
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = LwPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: LwSpace.xs),
      child: Material(
        color: active ? palette.accentWash : const Color(0x00000000),
        borderRadius: BorderRadius.circular(LwRadii.button),
        child: InkWell(
          borderRadius: BorderRadius.circular(LwRadii.button),
          onTap: onTap,
          child: SizedBox(
            height: LwSizes.target,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  PhosphorIcon(
                    icon,
                    size: LwSizes.icon,
                    color: active ? palette.accent : palette.textSecondary,
                  ),
                  const SizedBox(width: LwSpace.m),
                  Expanded(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        color: active ? palette.text : palette.textSecondary,
                      ),
                    ),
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
