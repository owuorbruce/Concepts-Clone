import 'package:archive/archive.dart';
import 'package:butterfly/api/file_system.dart';
import 'package:butterfly/api/open.dart';
import 'package:butterfly/api/save.dart';
import 'package:butterfly/bloc/document_bloc.dart';
import 'package:butterfly/renderers/renderer.dart';
import 'package:butterfly/src/generated/i18n/app_localizations.dart';
import 'package:butterfly_api/butterfly_api.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'object_pack_dialogs.dart';
import 'object_pack_manager.dart';
import 'object_save.dart';
import 'object_store.dart';

/// The pack manager over the app's pack storage.
ObjectPackManager objectPackManagerOf(BuildContext context) =>
    ObjectPackManager(context.read<ButterflyFileSystem>());

void _notify(BuildContext context, String text) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Runs [action]; on failure says nothing was changed and returns null.
Future<T?> _guard<T>(BuildContext context, Future<T> Function() action) async {
  final failed = AppLocalizations.of(context).amazeObjectActionFailed;
  try {
    return await action();
  } catch (e, stack) {
    debugPrint('Object library action failed: $e\n$stack');
    if (context.mounted) _notify(context, failed);
    return null;
  }
}

/// The selected renderers in drawing order, so the object stacks like the
/// artwork it came from.
List<Renderer<PadElement>> _inDrawingOrder(
  DocumentLoadSuccess state,
  List<Renderer<PadElement>> renderers,
) {
  final order = <String, int>{
    for (final (index, element) in state.page.content.indexed)
      ?element.id: index,
  };
  return [...renderers]..sort(
    (a, b) => (order[a.element.id] ?? -1).compareTo(order[b.element.id] ?? -1),
  );
}

/// Explains why [selection] can't be saved. False when it can't.
Future<bool> _checkSelection(
  BuildContext context,
  ObjectSelection selection,
) async {
  if (selection.canSave) return true;
  final loc = AppLocalizations.of(context);
  await showObjectMessage(
    context,
    title: loc.amazeObjectCannotSave,
    message: switch (selection.problem!) {
      .empty => loc.amazeObjectSelectionEmpty,
      .unsupported => loc.amazeObjectSelectionUnsupported,
      .missingAsset => loc.amazeObjectSelectionMissingAsset,
    },
  );
  return false;
}

/// Saves the selected artwork as a new object in a pack the user picks.
/// The drawing isn't changed and gets no history step.
Future<bool> saveSelectionAsObject(
  BuildContext context,
  DocumentBloc bloc,
  List<Renderer<PadElement>> renderers, {
  ObjectPackManager? manager,
}) async {
  final state = bloc.state;
  if (state is! DocumentLoadSuccess) return false;
  final loc = AppLocalizations.of(context);
  final ordered = _inDrawingOrder(state, renderers);
  final selection = prepareObjectSelection(
    state.data,
    ordered.map((renderer) => renderer.element),
  );
  if (!await _checkSelection(context, selection) || !context.mounted) {
    return false;
  }
  final packs = manager ?? objectPackManagerOf(context);
  final thumbnail = await renderObjectThumbnail(bloc, ordered, selection.rect);
  if (!context.mounted) return false;
  final target = await showSaveObjectDialog(
    context,
    manager: packs,
    thumbnail: thumbnail,
  );
  if (target == null || !context.mounted) return false;
  final saved = await _guard(context, () async {
    await packs.saveObject(
      target.packId,
      target.key,
      buildObjectComponent(selection, thumbnail: thumbnail),
    );
    return (await packs.getPack(target.packId))?.name ?? target.packId;
  });
  if (saved == null || !context.mounted) return false;
  _notify(
    context,
    loc.amazeObjectSaved(splitObjectName(target.key).name, saved),
  );
  return true;
}

/// Replaces the artwork of a saved object with the selection, after
/// asking. Copies already placed in drawings don't change.
Future<bool> replaceSavedObjectFromSelection(
  BuildContext context,
  DocumentBloc bloc,
  List<Renderer<PadElement>> renderers, {
  ObjectPackManager? manager,
}) async {
  final state = bloc.state;
  if (state is! DocumentLoadSuccess) return false;
  final loc = AppLocalizations.of(context);
  final ordered = _inDrawingOrder(state, renderers);
  final selection = prepareObjectSelection(
    state.data,
    ordered.map((renderer) => renderer.element),
  );
  if (!await _checkSelection(context, selection) || !context.mounted) {
    return false;
  }
  final packs = manager ?? objectPackManagerOf(context);
  final editable = [
    for (final pack in await packs.listEditablePacks())
      if (pack.objectCount > 0) pack,
  ];
  if (!context.mounted) return false;
  if (editable.isEmpty) {
    await showObjectMessage(
      context,
      title: loc.amazeObjectReplaceSaved,
      message: loc.amazeObjectNoSavedObjects,
    );
    return false;
  }
  final target = await showObjectPickerDialog(context, packs: editable);
  if (target == null || !context.mounted) return false;
  final name = splitObjectName(target.key).name;
  if (!await confirmObjectAction(
        context,
        title: loc.amazeObjectReplaceSaved,
        message: loc.amazeObjectReplaceQuestion(name),
        action: loc.amazeObjectReplace,
      ) ||
      !context.mounted) {
    return false;
  }
  final thumbnail = await renderObjectThumbnail(bloc, ordered, selection.rect);
  if (!context.mounted) return false;
  final done = await _guard(context, () async {
    await packs.replaceObject(
      target.packId,
      target.key,
      buildObjectComponent(selection, thumbnail: thumbnail),
    );
    return true;
  });
  if (done != true || !context.mounted) return false;
  _notify(context, loc.amazeObjectReplaced(name));
  return true;
}

/// Asks for a name and creates an empty pack.
Future<PersonalPack?> createPackFlow(
  BuildContext context,
  ObjectPackManager manager,
) async {
  final names = [for (final pack in await manager.listPacks()) pack.name];
  if (!context.mounted) return null;
  final info = await showPackInfoDialog(context, takenNames: names);
  if (info == null || !context.mounted) return null;
  return _guard(
    context,
    () => manager.createPack(
      name: info.name,
      description: info.description,
      author: info.author,
    ),
  );
}

/// Edits the name, description and author of [pack].
Future<PersonalPack?> editPackFlow(
  BuildContext context,
  ObjectPackManager manager,
  PersonalPack pack,
) async {
  final names = [
    for (final other in await manager.listPacks())
      if (other.id != pack.id) other.name,
  ];
  if (!context.mounted) return null;
  final metadata = pack.metadata;
  final info = await showPackInfoDialog(
    context,
    takenNames: names,
    initial: (
      name: pack.name,
      description: metadata?.description ?? '',
      author: metadata?.author ?? '',
    ),
  );
  if (info == null || !context.mounted) return null;
  return _guard(
    context,
    () => manager.updatePackInfo(
      pack.id,
      name: info.name,
      description: info.description,
      author: info.author,
    ),
  );
}

Future<PersonalPack?> duplicatePackFlow(
  BuildContext context,
  ObjectPackManager manager,
  PersonalPack pack,
) => _guard(context, () => manager.duplicatePack(pack.id));

/// Deletes [pack] after showing its name and object count.
Future<bool> deletePackFlow(
  BuildContext context,
  ObjectPackManager manager,
  PersonalPack pack,
) async {
  final loc = AppLocalizations.of(context);
  if (!await confirmObjectAction(
        context,
        title: loc.amazeObjectDeletePack,
        message: loc.amazeObjectDeletePackQuestion(pack.name, pack.objectCount),
        action: loc.amazeObjectDelete,
      ) ||
      !context.mounted) {
    return false;
  }
  return await _guard(context, () async {
        await manager.deletePack(pack.id);
        return true;
      }) ??
      false;
}

/// Exports or shares [pack] as its own `.bfly` file. Where sharing isn't
/// available (Linux), this saves the file instead.
Future<void> exportPackFlow(
  BuildContext context,
  PersonalPack pack, {
  bool share = false,
}) => _guard(
  context,
  () => exportData(context, pack.data, share: share, fileName: pack.name),
);

/// A ZIP with one `.bfly` file per pack of [packs], and nothing else.
Uint8List buildPacksZip(List<PersonalPack> packs) {
  final archive = Archive();
  final used = <String>{};
  for (final pack in packs) {
    final base = sanitizeExportFileName(pack.name);
    var name = base;
    for (var i = 2; !used.add(name.toLowerCase()); i++) {
      name = '$base ($i)';
    }
    final data = pack.data.exportAsBytes();
    archive.addFile(ArchiveFile('$name.bfly', data.length, data));
  }
  return ZipEncoder().encodeBytes(archive);
}

/// Asks which packs to export and saves them as one ZIP.
Future<void> exportPacksFlow(
  BuildContext context,
  ObjectPackManager manager, {
  Set<String> selected = const {},
}) async {
  final loc = AppLocalizations.of(context);
  final packs = await manager.listPacks();
  if (!context.mounted) return;
  if (packs.isEmpty) {
    await showObjectMessage(
      context,
      title: loc.amazeObjectExportPacks,
      message: loc.amazeObjectNothingToExport,
    );
    return;
  }
  final ids = await showExportPacksDialog(
    context,
    packs: [
      for (final pack in packs)
        (id: pack.id, name: pack.name, count: pack.objectCount),
    ],
    selected: selected,
  );
  if (ids == null || ids.isEmpty || !context.mounted) return;
  final chosen = [
    for (final pack in packs)
      if (ids.contains(pack.id)) pack,
  ];
  await _guard(
    context,
    () => exportZip(
      context,
      buildPacksZip(chosen),
      false,
      chosen.length == 1 ? chosen.single.name : loc.amazeObjects,
    ),
  );
}

/// Imports the pack in [bytes] after checking it and asking. A refused or
/// cancelled import changes nothing; a name already installed is never
/// replaced.
Future<PersonalPack?> importPackBytesFlow(
  BuildContext context,
  ObjectPackManager manager,
  Uint8List bytes,
) async {
  final loc = AppLocalizations.of(context);
  final check = checkObjectPackImport(bytes);
  final pack = check.pack;
  if (pack == null) {
    await showObjectMessage(
      context,
      title: loc.amazeObjectImportFailed,
      message:
          '${objectImportProblemText(loc, check.problem!)} '
          '${loc.amazeObjectImportUnchanged}',
    );
    return null;
  }
  if (!await showImportPackConfirmation(
        context,
        pack: pack,
        license: check.license,
      ) ||
      !context.mounted) {
    return null;
  }
  final installed = [for (final other in await manager.listPacks()) other.name];
  if (!context.mounted) return null;
  var name = getPackDisplayName(pack, loc.amazeObjectImportPack);
  final taken = installed.map((n) => n.toLowerCase()).toSet();
  if (taken.contains(name.toLowerCase())) {
    final choice = await showImportConflictDialog(context, name: name);
    if (choice == null || !context.mounted) return null;
    switch (choice) {
      case ImportConflictChoice.copy:
        name = uniqueObjectName(name, installed);
      case ImportConflictChoice.rename:
        final metadata = pack.getMetadata();
        final info = await showPackInfoDialog(
          context,
          takenNames: installed,
          initial: (
            name: uniqueObjectName(name, installed),
            description: metadata?.description ?? '',
            author: metadata?.author ?? '',
          ),
        );
        if (info == null || !context.mounted) return null;
        name = info.name;
    }
  }
  final added = await _guard(context, () => manager.addPack(pack, name: name));
  if (added != null && context.mounted) {
    _notify(context, loc.amazeObjectImported(added.name));
  }
  return added;
}

/// Picks a `.bfly` file and imports it as a pack.
Future<PersonalPack?> importPackFlow(
  BuildContext context,
  ObjectPackManager manager,
) async {
  final (bytes, _, _) = await importFile(context, [AssetFileType.note]);
  if (bytes == null || !context.mounted) return null;
  return importPackBytesFlow(context, manager, bytes);
}

/// Renames the saved object [entry].
Future<bool> renameObjectFlow(
  BuildContext context,
  ObjectPackManager manager,
  ObjectEntry entry,
) async {
  final pack = await manager.getPack(entry.packId);
  if (pack == null || !context.mounted) return false;
  final name = await showObjectRenameDialog(
    context,
    name: entry.name,
    taken: objectNamesIn(pack.objectKeys, entry.category),
  );
  if (name == null || name == entry.name || !context.mounted) return false;
  return await _guard(context, () async {
        await manager.renameObject(
          entry.packId,
          entry.key,
          objectKey(name, entry.category),
        );
        return true;
      }) ??
      false;
}

Future<String?> duplicateObjectFlow(
  BuildContext context,
  ObjectPackManager manager,
  ObjectEntry entry,
) => _guard(context, () => manager.duplicateObject(entry.packId, entry.key));

/// Moves [entry] to another category, a new one, or none.
Future<bool> changeObjectCategoryFlow(
  BuildContext context,
  ObjectPackManager manager,
  ObjectEntry entry,
) async {
  final pack = await manager.getPack(entry.packId);
  if (pack == null || !context.mounted) return false;
  final category = await showObjectCategoryDialog(
    context,
    current: entry.category,
    categories: pack.categories..sort(),
    isTaken: (category) =>
        objectNamesIn(pack.objectKeys, category).contains(entry.name),
  );
  if (category == null || !context.mounted) return false;
  final next = category.isEmpty ? null : category;
  if (next == entry.category) return false;
  return await _guard(context, () async {
        await manager.renameObject(
          entry.packId,
          entry.key,
          objectKey(entry.name, next),
        );
        return true;
      }) ??
      false;
}

/// Copies [entry] into another pack the user can change.
Future<bool> copyObjectToPackFlow(
  BuildContext context,
  ObjectPackManager manager,
  ObjectEntry entry,
) async {
  final loc = AppLocalizations.of(context);
  final targets = [
    for (final pack in await manager.listEditablePacks())
      if (pack.id != entry.packId) pack,
  ];
  if (!context.mounted) return false;
  if (targets.isEmpty) {
    await showObjectMessage(
      context,
      title: loc.amazeObjectCopyToPack,
      message: loc.amazeObjectNoOtherPacks,
    );
    return false;
  }
  final target = await showPackPickerDialog(
    context,
    title: loc.amazeObjectCopyToPack,
    packs: targets,
  );
  if (target == null || !context.mounted) return false;
  final key = await _guard(
    context,
    () => manager.copyObjectToPack(entry.packId, entry.key, target),
  );
  if (key == null || !context.mounted) return false;
  final name = targets.firstWhere((pack) => pack.id == target).name;
  _notify(context, loc.amazeObjectCopied(name, splitObjectName(key).name));
  return true;
}

/// Deletes [entry] after asking. Placed copies stay in drawings.
Future<bool> deleteObjectFlow(
  BuildContext context,
  ObjectPackManager manager,
  ObjectEntry entry,
) async {
  final loc = AppLocalizations.of(context);
  if (!await confirmObjectAction(
        context,
        title: loc.amazeObjectDelete,
        message: loc.amazeObjectDeleteQuestion(entry.name, entry.packName),
        action: loc.amazeObjectDelete,
      ) ||
      !context.mounted) {
    return false;
  }
  return await _guard(context, () async {
        await manager.deleteObject(entry.packId, entry.key);
        return true;
      }) ??
      false;
}
