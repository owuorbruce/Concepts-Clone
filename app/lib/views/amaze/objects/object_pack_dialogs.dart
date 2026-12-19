import 'package:butterfly_api/butterfly_api.dart';
import 'package:butterfly/src/generated/i18n/app_localizations.dart';
import 'package:butterfly/theme/components/lw_controls.dart';
import 'package:butterfly/theme/components/lw_overlays.dart';
import 'package:butterfly/theme/linewild_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'object_pack_manager.dart';
import 'object_store.dart';

/// The message for a [ObjectNameProblem].
String objectNameProblemText(AppLocalizations loc, ObjectNameProblem problem) =>
    switch (problem) {
      .empty => loc.amazeObjectNameEmpty,
      .tooLong => loc.amazeObjectNameTooLong(kObjectNameMaxLength),
      .invalidCharacters || .reserved => loc.amazeObjectNameInvalid,
      .taken => loc.amazeObjectNameTaken,
    };

/// The message for a refused import.
String objectImportProblemText(
  AppLocalizations loc,
  ObjectPackImportProblem problem,
) => switch (problem) {
  .tooLarge => loc.amazeObjectImportTooLarge,
  .notAnArchive => loc.amazeObjectImportNotArchive,
  .notAPack => loc.amazeObjectImportNotPack,
  .unsafePaths => loc.amazeObjectImportUnsafe,
  .malformedObjects => loc.amazeObjectImportMalformed,
  .tooManyObjects => loc.amazeObjectImportTooMany,
};

/// Asks before a library action. True when confirmed.
Future<bool> confirmObjectAction(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async {
  final loc = MaterialLocalizations.of(context);
  final result = await showLwDialog<bool>(
    context: context,
    builder: (context) => LwDialog(
      key: const ValueKey('amaze-objects-confirm'),
      title: title,
      content: Text(message),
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

/// A message with an OK button.
Future<void> showObjectMessage(
  BuildContext context, {
  required String title,
  required String message,
}) => showLwDialog<void>(
  context: context,
  builder: (context) => LwDialog(
    key: const ValueKey('amaze-objects-message'),
    title: title,
    content: Text(message),
    actions: [
      LwButton.primary(
        key: const ValueKey('amaze-objects-message-ok'),
        label: MaterialLocalizations.of(context).okButtonLabel,
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
  ),
);

/// A validation message under a field, in the error color.
class _FieldError extends StatelessWidget {
  const _FieldError(this.text, {this.fieldKey});

  final String? text;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) {
    final text = this.text;
    if (text == null) return const SizedBox(height: LwSpace.s);
    return Padding(
      padding: const EdgeInsets.only(top: LwSpace.xs, bottom: LwSpace.s),
      child: Text(
        text,
        key: fieldKey,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    );
  }
}

/// The name, description and author of a pack, as entered.
typedef PackInfo = ({String name, String description, String author});

/// Asks for a pack's name, description and author: empty for a new pack,
/// or [initial] to edit one. [takenNames] are the other packs' names.
Future<PackInfo?> showPackInfoDialog(
  BuildContext context, {
  PackInfo? initial,
  Iterable<String> takenNames = const [],
}) => showLwDialog<PackInfo>(
  context: context,
  builder: (context) =>
      _PackInfoDialog(initial: initial, takenNames: takenNames.toList()),
);

class _PackInfoDialog extends StatefulWidget {
  const _PackInfoDialog({this.initial, required this.takenNames});

  final PackInfo? initial;
  final List<String> takenNames;

  @override
  State<_PackInfoDialog> createState() => _PackInfoDialogState();
}

class _PackInfoDialogState extends State<_PackInfoDialog> {
  late final _name = TextEditingController(text: widget.initial?.name);
  late final _description = TextEditingController(
    text: widget.initial?.description,
  );
  late final _author = TextEditingController(text: widget.initial?.author);
  ObjectNameProblem? _problem;
  bool _tried = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _author.dispose();
    super.dispose();
  }

  ObjectNameProblem? _validate() =>
      validateObjectName(_name.text, taken: widget.takenNames);

  void _submit() {
    final problem = _validate();
    if (problem != null) {
      setState(() {
        _tried = true;
        _problem = problem;
      });
      return;
    }
    Navigator.of(context).pop((
      name: _name.text.trim(),
      description: _description.text.trim(),
      author: _author.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    return LwDialog(
      key: const ValueKey('amaze-pack-info-dialog'),
      title: widget.initial == null
          ? loc.amazeObjectCreatePack
          : loc.amazeObjectEditPack,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LwTextField(
            key: const ValueKey('amaze-pack-info-name'),
            controller: _name,
            label: loc.amazeObjectNameLabel,
            autofocus: true,
            onChanged: (_) {
              if (_tried) setState(() => _problem = _validate());
            },
            onSubmitted: (_) => _submit(),
          ),
          _FieldError(
            _problem == null ? null : objectNameProblemText(loc, _problem!),
            fieldKey: const ValueKey('amaze-pack-info-error'),
          ),
          LwTextField(
            key: const ValueKey('amaze-pack-info-description'),
            controller: _description,
            label: loc.amazeObjectPackDescriptionLabel,
          ),
          const SizedBox(height: LwSpace.m),
          LwTextField(
            key: const ValueKey('amaze-pack-info-author'),
            controller: _author,
            label: loc.amazeObjectPackAuthorLabel,
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        LwButton.quiet(
          key: const ValueKey('amaze-pack-info-cancel'),
          label: MaterialLocalizations.of(context).cancelButtonLabel,
          onPressed: () => Navigator.of(context).pop(),
        ),
        LwButton.primary(
          key: const ValueKey('amaze-pack-info-save'),
          label: widget.initial == null
              ? loc.amazeObjectCreatePack
              : loc.amazeObjectSave,
          onPressed: _submit,
        ),
      ],
    );
  }
}

/// Names of the objects in [keys] that are in [category] (null: none).
Set<String> objectNamesIn(Iterable<String> keys, String? category) => {
  for (final key in keys)
    if (splitObjectName(key).category == category) splitObjectName(key).name,
};

/// Where and as what a new object is saved.
typedef ObjectSaveTarget = ({String packId, String key});

/// Asks where and as what to save a selection: shows [thumbnail], a name,
/// the destination pack (empty packs too, or a new one made on the spot)
/// and a category. Remembers the last destination.
Future<ObjectSaveTarget?> showSaveObjectDialog(
  BuildContext context, {
  required ObjectPackManager manager,
  Uint8List? thumbnail,
}) => showLwDialog<ObjectSaveTarget>(
  context: context,
  builder: (context) =>
      _SaveObjectDialog(manager: manager, thumbnail: thumbnail),
);

class _SaveObjectDialog extends StatefulWidget {
  const _SaveObjectDialog({required this.manager, this.thumbnail});

  final ObjectPackManager manager;
  final Uint8List? thumbnail;

  @override
  State<_SaveObjectDialog> createState() => _SaveObjectDialogState();
}

class _SaveObjectDialogState extends State<_SaveObjectDialog> {
  final _name = TextEditingController();
  final _category = TextEditingController();
  List<PersonalPack>? _packs;
  List<String> _allPackNames = const [];
  String? _packId;
  String? _nameError;
  String? _categoryError;
  bool _tried = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _category.dispose();
    super.dispose();
  }

  Future<void> _load({String? select}) async {
    final (all, prefs) = await (
      widget.manager.listPacks(),
      SharedPreferences.getInstance(),
    ).wait;
    if (!mounted) return;
    final packs = [
      for (final pack in all)
        if (pack.editable) pack,
    ];
    final last = prefs.getString(kObjectLastSavePackKey);
    setState(() {
      _packs = packs;
      _allPackNames = [for (final pack in all) pack.name];
      _packId =
          select ??
          _packId ??
          (packs.any((p) => p.id == last) ? last : packs.firstOrNull?.id);
      if (select == null && _category.text.isEmpty && _packId == last) {
        _category.text = prefs.getString(kObjectLastSaveCategoryKey) ?? '';
      }
    });
  }

  PersonalPack? get _pack =>
      _packs?.where((pack) => pack.id == _packId).firstOrNull;

  Future<void> _createPack() async {
    final info = await showPackInfoDialog(context, takenNames: _allPackNames);
    if (info == null || !mounted) return;
    final pack = await widget.manager.createPack(
      name: info.name,
      description: info.description,
      author: info.author,
    );
    await _load(select: pack.id);
  }

  bool _validate() {
    final loc = AppLocalizations.of(context);
    final category = _category.text.trim();
    final categoryProblem = category.isEmpty
        ? null
        : validateObjectName(category);
    final pack = _pack;
    final nameProblem = validateObjectName(
      _name.text,
      taken: pack == null
          ? const []
          : objectNamesIn(pack.objectKeys, category.isEmpty ? null : category),
    );
    setState(() {
      _nameError = nameProblem == null
          ? null
          : objectNameProblemText(loc, nameProblem);
      _categoryError = categoryProblem == null
          ? null
          : objectNameProblemText(loc, categoryProblem);
    });
    return nameProblem == null && categoryProblem == null && pack != null;
  }

  void _submit() {
    _tried = true;
    if (!_validate()) return;
    final category = _category.text.trim();
    Navigator.of(context).pop((
      packId: _packId!,
      key: objectKey(_name.text, category.isEmpty ? null : category),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final palette = LwPalette.of(context);
    final packs = _packs;
    final pack = _pack;
    final thumbnail = widget.thumbnail;
    return LwDialog(
      key: const ValueKey('amaze-save-object-dialog'),
      title: loc.amazeObjectSaveAsObject,
      width: 440,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            key: const ValueKey('amaze-save-object-preview'),
            height: 140,
            decoration: BoxDecoration(
              color: palette.track,
              borderRadius: BorderRadius.circular(LwRadii.card),
              border: Border.all(color: palette.hairline),
            ),
            padding: const EdgeInsets.all(LwSpace.m),
            child: thumbnail == null
                ? Center(
                    child: PhosphorIcon(
                      PhosphorIconsLight.shapes,
                      size: 48,
                      color: palette.textSecondary,
                    ),
                  )
                : Image.memory(
                    thumbnail,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                  ),
          ),
          const SizedBox(height: LwSpace.l),
          LwTextField(
            key: const ValueKey('amaze-save-object-name'),
            controller: _name,
            label: loc.amazeObjectNameLabel,
            autofocus: true,
            onChanged: (_) {
              if (_tried) _validate();
            },
            onSubmitted: (_) => _submit(),
          ),
          _FieldError(
            _nameError,
            fieldKey: const ValueKey('amaze-save-object-name-error'),
          ),
          Row(
            children: [
              Expanded(
                child: packs == null
                    ? const LinearProgressIndicator()
                    : InputDecorator(
                        decoration: InputDecoration(
                          labelText: loc.amazeObjectPackLabel,
                          isDense: true,
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            key: const ValueKey('amaze-save-object-pack'),
                            value: pack?.id,
                            isExpanded: true,
                            isDense: true,
                            items: [
                              for (final pack in packs)
                                DropdownMenuItem(
                                  value: pack.id,
                                  child: Text(
                                    '${pack.name} · '
                                    '${loc.amazeObjectObjectCount(pack.objectCount)}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (value) => setState(() {
                              _packId = value;
                              if (_tried) _validate();
                            }),
                          ),
                        ),
                      ),
              ),
              const SizedBox(width: LwSpace.s),
              LwButton(
                key: const ValueKey('amaze-save-object-new-pack'),
                label: loc.amazeObjectNewPack,
                icon: const PhosphorIcon(PhosphorIconsLight.plus, size: 18),
                onPressed: packs == null ? null : _createPack,
              ),
            ],
          ),
          if (packs != null && packs.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: LwSpace.s),
              child: Text(
                loc.amazeObjectNoPersonalPacks,
                style: TextStyle(color: palette.textSecondary),
              ),
            ),
          const SizedBox(height: LwSpace.m),
          LwTextField(
            key: const ValueKey('amaze-save-object-category'),
            controller: _category,
            label: loc.amazeObjectCategoryLabel,
            hint: loc.amazeObjectCategoryHint,
            onChanged: (_) {
              if (_tried) _validate();
            },
            onSubmitted: (_) => _submit(),
          ),
          _FieldError(_categoryError),
          if (pack != null && pack.categories.isNotEmpty)
            Wrap(
              spacing: LwSpace.xs,
              runSpacing: LwSpace.xs,
              children: [
                for (final category in pack.categories)
                  LwChip(
                    key: ValueKey((
                      'amaze-save-object-category-chip',
                      category,
                    )),
                    label: category,
                    selected: _category.text.trim() == category,
                    onSelected: (_) => setState(() {
                      _category.text = category;
                      if (_tried) _validate();
                    }),
                  ),
              ],
            ),
        ],
      ),
      actions: [
        LwButton.quiet(
          key: const ValueKey('amaze-save-object-cancel'),
          label: MaterialLocalizations.of(context).cancelButtonLabel,
          onPressed: () => Navigator.of(context).pop(),
        ),
        LwButton.primary(
          key: const ValueKey('amaze-save-object-save'),
          label: loc.amazeObjectSave,
          onPressed: pack == null ? null : _submit,
        ),
      ],
    );
  }
}

/// Asks for a new name of an object; [taken] are the other names in its
/// pack and category.
Future<String?> showObjectRenameDialog(
  BuildContext context, {
  required String name,
  required Iterable<String> taken,
}) => showLwDialog<String>(
  context: context,
  builder: (context) => _ObjectRenameDialog(
    name: name,
    taken: [
      for (final other in taken)
        if (other != name) other,
    ],
  ),
);

class _ObjectRenameDialog extends StatefulWidget {
  const _ObjectRenameDialog({required this.name, required this.taken});

  final String name;
  final List<String> taken;

  @override
  State<_ObjectRenameDialog> createState() => _ObjectRenameDialogState();
}

class _ObjectRenameDialogState extends State<_ObjectRenameDialog> {
  late final _name = TextEditingController(text: widget.name);
  ObjectNameProblem? _problem;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final problem = validateObjectName(_name.text, taken: widget.taken);
    if (problem != null) {
      setState(() => _problem = problem);
      return;
    }
    Navigator.of(context).pop(_name.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    return LwDialog(
      key: const ValueKey('amaze-object-rename-dialog'),
      title: loc.amazeObjectRename,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LwTextField(
            key: const ValueKey('amaze-object-rename-name'),
            controller: _name,
            label: loc.amazeObjectNameLabel,
            autofocus: true,
            onSubmitted: (_) => _submit(),
          ),
          _FieldError(
            _problem == null ? null : objectNameProblemText(loc, _problem!),
            fieldKey: const ValueKey('amaze-object-rename-error'),
          ),
        ],
      ),
      actions: [
        LwButton.quiet(
          label: MaterialLocalizations.of(context).cancelButtonLabel,
          onPressed: () => Navigator.of(context).pop(),
        ),
        LwButton.primary(
          key: const ValueKey('amaze-object-rename-save'),
          label: loc.amazeObjectRename,
          onPressed: _submit,
        ),
      ],
    );
  }
}

/// Asks for an object's new category: one of [categories], a new one, or
/// none (the empty string). [isTaken] says whether the object's name is
/// used in a category already.
Future<String?> showObjectCategoryDialog(
  BuildContext context, {
  required String? current,
  required List<String> categories,
  required bool Function(String? category) isTaken,
}) => showLwDialog<String>(
  context: context,
  builder: (context) => _ObjectCategoryDialog(
    current: current,
    categories: categories,
    isTaken: isTaken,
  ),
);

class _ObjectCategoryDialog extends StatefulWidget {
  const _ObjectCategoryDialog({
    required this.current,
    required this.categories,
    required this.isTaken,
  });

  final String? current;
  final List<String> categories;
  final bool Function(String? category) isTaken;

  @override
  State<_ObjectCategoryDialog> createState() => _ObjectCategoryDialogState();
}

class _ObjectCategoryDialogState extends State<_ObjectCategoryDialog> {
  late String? _selected = widget.current;
  final _new = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _new.dispose();
    super.dispose();
  }

  void _submit() {
    final loc = AppLocalizations.of(context);
    final typed = _new.text.trim();
    final category = typed.isNotEmpty ? typed : _selected;
    if (typed.isNotEmpty) {
      final problem = validateObjectName(typed);
      if (problem != null) {
        setState(() => _error = objectNameProblemText(loc, problem));
        return;
      }
    }
    if (category != widget.current && widget.isTaken(category)) {
      setState(() => _error = loc.amazeObjectNameTaken);
      return;
    }
    Navigator.of(context).pop(category ?? '');
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    Widget option(String? category) => LwChip(
      key: ValueKey(('amaze-object-category-option', category ?? '')),
      label: category ?? loc.amazeObjectCategoryHint,
      selected: _new.text.trim().isEmpty && _selected == category,
      onSelected: (_) => setState(() {
        _selected = category;
        _new.clear();
        _error = null;
      }),
    );
    return LwDialog(
      key: const ValueKey('amaze-object-category-dialog'),
      title: loc.amazeObjectChangeCategory,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: LwSpace.xs,
            runSpacing: LwSpace.xs,
            children: [
              option(null),
              for (final category in widget.categories) option(category),
            ],
          ),
          const SizedBox(height: LwSpace.l),
          LwTextField(
            key: const ValueKey('amaze-object-category-new'),
            controller: _new,
            label: loc.amazeObjectNewCategory,
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _submit(),
          ),
          _FieldError(
            _error,
            fieldKey: const ValueKey('amaze-object-category-error'),
          ),
        ],
      ),
      actions: [
        LwButton.quiet(
          label: MaterialLocalizations.of(context).cancelButtonLabel,
          onPressed: () => Navigator.of(context).pop(),
        ),
        LwButton.primary(
          key: const ValueKey('amaze-object-category-save'),
          label: loc.amazeObjectSave,
          onPressed: _submit,
        ),
      ],
    );
  }
}

/// Asks for one of [packs]; returns its id.
Future<String?> showPackPickerDialog(
  BuildContext context, {
  required String title,
  required List<PersonalPack> packs,
}) {
  final loc = AppLocalizations.of(context);
  return showLwDialog<String>(
    context: context,
    builder: (context) => LwDialog(
      key: const ValueKey('amaze-pack-picker'),
      title: title,
      onClose: () => Navigator.of(context).pop(),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final pack in packs)
            ListTile(
              key: ValueKey(('amaze-pack-picker-item', pack.id)),
              leading: const PhosphorIcon(PhosphorIconsLight.package),
              title: Text(pack.name),
              subtitle: Text(loc.amazeObjectObjectCount(pack.objectCount)),
              onTap: () => Navigator.of(context).pop(pack.id),
            ),
        ],
      ),
    ),
  );
}

/// Asks which saved object a selection replaces: the objects of [packs],
/// by pack.
Future<ObjectSaveTarget?> showObjectPickerDialog(
  BuildContext context, {
  required List<PersonalPack> packs,
}) {
  final loc = AppLocalizations.of(context);
  return showLwDialog<ObjectSaveTarget>(
    context: context,
    builder: (context) => LwDialog(
      key: const ValueKey('amaze-object-picker'),
      title: loc.amazeObjectChooseObject,
      onClose: () => Navigator.of(context).pop(),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final pack in packs)
            if (pack.objectCount > 0) ...[
              Padding(
                padding: const EdgeInsets.only(
                  top: LwSpace.m,
                  bottom: LwSpace.xs,
                ),
                child: Text(
                  pack.name,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              for (final key in pack.objectKeys..sort())
                ListTile(
                  key: ValueKey(('amaze-object-picker-item', pack.id, key)),
                  dense: true,
                  title: Text(splitObjectName(key).name),
                  subtitle: switch (splitObjectName(key).category) {
                    final category? => Text(category),
                    null => null,
                  },
                  onTap: () =>
                      Navigator.of(context).pop((packId: pack.id, key: key)),
                ),
            ],
        ],
      ),
    ),
  );
}

/// Asks which of [packs] to export; [selected] start checked.
Future<List<String>?> showExportPacksDialog(
  BuildContext context, {
  required List<({String id, String name, int count})> packs,
  Set<String> selected = const {},
}) => showLwDialog<List<String>>(
  context: context,
  builder: (context) => _ExportPacksDialog(packs: packs, selected: selected),
);

class _ExportPacksDialog extends StatefulWidget {
  const _ExportPacksDialog({required this.packs, required this.selected});

  final List<({String id, String name, int count})> packs;
  final Set<String> selected;

  @override
  State<_ExportPacksDialog> createState() => _ExportPacksDialogState();
}

class _ExportPacksDialogState extends State<_ExportPacksDialog> {
  late final _selected = {...widget.selected};

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    return LwDialog(
      key: const ValueKey('amaze-export-packs-dialog'),
      title: loc.amazeObjectExportSelect,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final pack in widget.packs)
            CheckboxListTile(
              key: ValueKey(('amaze-export-packs-item', pack.id)),
              value: _selected.contains(pack.id),
              title: Text(pack.name),
              subtitle: Text(loc.amazeObjectObjectCount(pack.count)),
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: (value) => setState(
                () => value == true
                    ? _selected.add(pack.id)
                    : _selected.remove(pack.id),
              ),
            ),
        ],
      ),
      actions: [
        LwButton.quiet(
          label: MaterialLocalizations.of(context).cancelButtonLabel,
          onPressed: () => Navigator.of(context).pop(),
        ),
        LwButton.primary(
          key: const ValueKey('amaze-export-packs-ok'),
          label: loc.amazeObjectExportZip,
          onPressed: _selected.isEmpty
              ? null
              : () => Navigator.of(context).pop([
                  for (final pack in widget.packs)
                    if (_selected.contains(pack.id)) pack.id,
                ]),
        ),
      ],
    );
  }
}

/// Shows what an import would add and asks before it does.
Future<bool> showImportPackConfirmation(
  BuildContext context, {
  required NoteData pack,
  required String license,
}) async {
  final loc = AppLocalizations.of(context);
  final metadata = pack.getMetadata();
  final count = pack.getComponents().length;
  Widget fact(String label, String value, String key) => value.trim().isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: LwSpace.s),
          child: Column(
            key: ValueKey(('amaze-import-pack-fact', key)),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.labelMedium),
              Text(value),
            ],
          ),
        );
  final result = await showLwDialog<bool>(
    context: context,
    builder: (context) => LwDialog(
      key: const ValueKey('amaze-import-pack-dialog'),
      title: loc.amazeObjectImportQuestion,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          fact(loc.amazeObjectNameLabel, metadata?.name ?? '', 'name'),
          fact(loc.amazeObjectAuthor, metadata?.author ?? '', 'author'),
          fact(
            loc.amazeObjectDescription,
            metadata?.description ?? '',
            'description',
          ),
          fact(
            loc.amazeObjectPackObjects,
            loc.amazeObjectObjectCount(count),
            'count',
          ),
          fact(loc.amazeObjectLicense, license, 'license'),
        ],
      ),
      actions: [
        LwButton.quiet(
          key: const ValueKey('amaze-import-pack-cancel'),
          label: MaterialLocalizations.of(context).cancelButtonLabel,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        LwButton.primary(
          key: const ValueKey('amaze-import-pack-ok'),
          label: loc.amazeObjectImport,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// What to do when an imported pack's name is already installed.
enum ImportConflictChoice { copy, rename }

Future<ImportConflictChoice?> showImportConflictDialog(
  BuildContext context, {
  required String name,
}) {
  final loc = AppLocalizations.of(context);
  return showLwDialog<ImportConflictChoice>(
    context: context,
    builder: (context) => LwDialog(
      key: const ValueKey('amaze-import-conflict-dialog'),
      title: loc.amazeObjectImportPack,
      content: Text(loc.amazeObjectImportConflict(name)),
      actions: [
        LwButton.quiet(
          key: const ValueKey('amaze-import-conflict-cancel'),
          label: MaterialLocalizations.of(context).cancelButtonLabel,
          onPressed: () => Navigator.of(context).pop(),
        ),
        LwButton(
          key: const ValueKey('amaze-import-conflict-rename'),
          label: loc.amazeObjectChooseOtherName,
          onPressed: () =>
              Navigator.of(context).pop(ImportConflictChoice.rename),
        ),
        LwButton.primary(
          key: const ValueKey('amaze-import-conflict-copy'),
          label: loc.amazeObjectImportAsCopy,
          onPressed: () => Navigator.of(context).pop(ImportConflictChoice.copy),
        ),
      ],
    ),
  );
}
