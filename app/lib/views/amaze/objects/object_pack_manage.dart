import 'package:butterfly/src/generated/i18n/app_localizations.dart';
import 'package:butterfly/theme/components/lw_controls.dart';
import 'package:butterfly/theme/components/lw_overlays.dart';
import 'package:butterfly/theme/linewild_tokens.dart';
import 'package:lw_sysapi/lw_sysapi.dart' show supportsShare;
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import 'object_pack_actions.dart';
import 'object_pack_manager.dart';
import 'object_store.dart';

/// Shows every pack: the user's own (empty ones too) with their actions,
/// and the protected built-in packs. [bundled] are the app's packs as the
/// Objects panel loaded them; [hidden] the packs hidden from the panel,
/// changed through [onSetHidden].
Future<void> showManagePacks(
  BuildContext context, {
  required ObjectPackManager manager,
  required List<ObjectPack> bundled,
  required Set<String> hidden,
  required Future<void> Function(String packId, bool hidden) onSetHidden,
}) => showLwDialog<void>(
  context: context,
  builder: (context) => ManagePacksDialog(
    manager: manager,
    bundled: bundled,
    hidden: hidden,
    onSetHidden: onSetHidden,
  ),
);

class ManagePacksDialog extends StatefulWidget {
  const ManagePacksDialog({
    super.key,
    required this.manager,
    required this.bundled,
    required this.hidden,
    required this.onSetHidden,
  });

  final ObjectPackManager manager;
  final List<ObjectPack> bundled;
  final Set<String> hidden;
  final Future<void> Function(String packId, bool hidden) onSetHidden;

  @override
  State<ManagePacksDialog> createState() => _ManagePacksDialogState();
}

class _ManagePacksDialogState extends State<ManagePacksDialog> {
  List<PersonalPack>? _packs;
  late final Set<String> _hidden = {...widget.hidden};

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final packs = await widget.manager.listPacks();
    if (mounted) setState(() => _packs = packs);
  }

  Future<void> _run(Future<Object?> Function() action) async {
    await action();
    await _reload();
  }

  Future<void> _toggleHidden(String id) async {
    final hide = !_hidden.contains(id);
    await widget.onSetHidden(id, hide);
    if (!mounted) return;
    setState(() => hide ? _hidden.add(id) : _hidden.remove(id));
  }

  Widget _badge(String label, {Key? key}) {
    final palette = LwPalette.of(context);
    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: LwSpace.s, vertical: 2),
      decoration: BoxDecoration(
        color: palette.track,
        borderRadius: BorderRadius.circular(LwRadii.pill),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: palette.textSecondary),
      ),
    );
  }

  Widget _row({
    required String id,
    required String name,
    required int count,
    required bool protected,
    required List<Widget> menu,
    Widget? hint,
  }) {
    final loc = AppLocalizations.of(context);
    final hidden = _hidden.contains(id);
    return Padding(
      key: ValueKey(('amaze-manage-pack', id)),
      padding: const EdgeInsets.symmetric(vertical: LwSpace.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: LwSpace.s, right: LwSpace.m),
            child: PhosphorIcon(PhosphorIconsLight.package, size: 22),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 2),
                Wrap(
                  spacing: LwSpace.xs,
                  runSpacing: LwSpace.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      loc.amazeObjectObjectCount(count),
                      key: ValueKey(('amaze-manage-pack-count', id)),
                    ),
                    if (protected)
                      _badge(
                        loc.amazeObjectProtected,
                        key: ValueKey(('amaze-manage-pack-protected', id)),
                      ),
                    if (hidden)
                      _badge(
                        loc.amazeObjectHidden,
                        key: ValueKey(('amaze-manage-pack-hidden', id)),
                      ),
                    if (count == 0)
                      _badge(
                        loc.amazeObjectEmpty,
                        key: ValueKey(('amaze-manage-pack-empty', id)),
                      ),
                  ],
                ),
                ?hint,
              ],
            ),
          ),
          MenuAnchor(
            menuChildren: [
              ...menu,
              MenuItemButton(
                key: ValueKey(('amaze-manage-pack-hide', id)),
                leadingIcon: PhosphorIcon(
                  hidden ? PhosphorIconsLight.eye : PhosphorIconsLight.eyeSlash,
                ),
                onPressed: () => _toggleHidden(id),
                child: Text(
                  hidden ? loc.amazeObjectShowPack : loc.amazeObjectHidePack,
                ),
              ),
            ],
            builder: (context, controller, _) => IconButton(
              key: ValueKey(('amaze-manage-pack-menu', id)),
              tooltip: loc.amazeObjectPackOptions,
              icon: const PhosphorIcon(PhosphorIconsLight.dotsThreeVertical),
              onPressed: () =>
                  controller.isOpen ? controller.close() : controller.open(),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _personalMenu(PersonalPack pack) {
    final loc = AppLocalizations.of(context);
    final manager = widget.manager;
    MenuItemButton item(
      String action,
      IconData icon,
      String label,
      Future<Object?> Function() run,
    ) => MenuItemButton(
      key: ValueKey(('amaze-manage-pack-$action', pack.id)),
      leadingIcon: PhosphorIcon(icon),
      onPressed: () => _run(run),
      child: Text(label),
    );
    return [
      item(
        'edit',
        PhosphorIconsLight.pencilSimple,
        loc.amazeObjectEditPack,
        () => editPackFlow(context, manager, pack),
      ),
      item(
        'duplicate',
        PhosphorIconsLight.copy,
        loc.amazeObjectDuplicatePack,
        () => duplicatePackFlow(context, manager, pack),
      ),
      item(
        'export',
        PhosphorIconsLight.export,
        loc.amazeObjectExportPack,
        () => exportPackFlow(context, pack),
      ),
      if (supportsShare())
        item(
          'share',
          PhosphorIconsLight.shareNetwork,
          loc.amazeObjectSharePack,
          () => exportPackFlow(context, pack, share: true),
        ),
      item(
        'delete',
        PhosphorIconsLight.trash,
        loc.amazeObjectDeletePack,
        () => deletePackFlow(context, manager, pack),
      ),
    ];
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: LwSpace.m, bottom: LwSpace.xs),
    child: Text(text, style: Theme.of(context).textTheme.labelLarge),
  );

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final palette = LwPalette.of(context);
    final packs = _packs;
    final personal = [
      for (final pack in packs ?? const <PersonalPack>[])
        if (pack.editable) pack,
    ];
    final core = [
      for (final pack in packs ?? const <PersonalPack>[])
        if (pack.isCore && pack.objectCount > 0) pack,
    ];
    final manager = widget.manager;
    return LwDialog(
      key: const ValueKey('amaze-manage-packs'),
      title: loc.amazeObjectManagePacks,
      width: 560,
      onClose: () => Navigator.of(context).pop(),
      content: packs == null
          ? const Padding(
              padding: EdgeInsets.all(LwSpace.xl),
              child: Center(child: CircularProgressIndicator()),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _heading(loc.amazeObjectYourPacks),
                if (personal.isEmpty)
                  Text(
                    loc.amazeObjectNoPersonalPacks,
                    key: const ValueKey('amaze-manage-packs-none'),
                    style: TextStyle(color: palette.textSecondary),
                  ),
                for (final pack in personal)
                  _row(
                    id: pack.id,
                    name: pack.name,
                    count: pack.objectCount,
                    protected: false,
                    menu: _personalMenu(pack),
                    hint: pack.objectCount == 0
                        ? Padding(
                            padding: const EdgeInsets.only(top: LwSpace.xs),
                            child: Text(
                              loc.amazeObjectEmptyPackHint,
                              key: ValueKey((
                                'amaze-manage-pack-empty-hint',
                                pack.id,
                              )),
                              style: TextStyle(color: palette.textSecondary),
                            ),
                          )
                        : null,
                  ),
                _heading(loc.amazeObjectProtectedPacks),
                for (final pack in core)
                  _row(
                    id: pack.id,
                    name: pack.name,
                    count: pack.objectCount,
                    protected: true,
                    menu: const [],
                  ),
                for (final pack in widget.bundled)
                  _row(
                    id: pack.id,
                    name: pack.name,
                    count: pack.objects.length,
                    protected: true,
                    menu: const [],
                  ),
              ],
            ),
      actions: [
        LwButton(
          key: const ValueKey('amaze-manage-packs-import'),
          label: loc.amazeObjectImportPack,
          icon: const PhosphorIcon(PhosphorIconsLight.downloadSimple, size: 18),
          onPressed: () => _run(() => importPackFlow(context, manager)),
        ),
        LwButton(
          key: const ValueKey('amaze-manage-packs-export'),
          label: loc.amazeObjectExportPacks,
          icon: const PhosphorIcon(PhosphorIconsLight.export, size: 18),
          onPressed: () => _run(() => exportPacksFlow(context, manager)),
        ),
        LwButton.primary(
          key: const ValueKey('amaze-manage-packs-create'),
          label: loc.amazeObjectCreatePack,
          icon: const PhosphorIcon(PhosphorIconsLight.plus, size: 18),
          onPressed: () => _run(() => createPackFlow(context, manager)),
        ),
      ],
    );
  }
}
