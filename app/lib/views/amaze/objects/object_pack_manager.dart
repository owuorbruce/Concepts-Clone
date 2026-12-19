import 'package:archive/archive.dart';
import 'package:butterfly/api/file_system.dart';
import 'package:butterfly/models/defaults.dart';
import 'package:butterfly_api/butterfly_api.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'object_favorites.dart';
import 'object_history.dart';
import 'object_library_settings.dart';
import 'object_store.dart';

/// Bumped whenever a pack or object of the library is saved, changed or
/// removed, so an open object library loads again without a restart.
final objectLibraryChanges = ValueNotifier<int>(0);

/// The pack the last object was saved to (its file name), and its
/// category, so the next save starts there.
const kObjectLastSavePackKey = 'amaze.objects.lastSavePack';
const kObjectLastSaveCategoryKey = 'amaze.objects.lastSaveCategory';

/// The longest object, category or pack name.
const kObjectNameMaxLength = 80;

/// Imports bigger than this are refused before they are opened.
const kObjectPackImportMaxBytes = 64 * 1024 * 1024;

/// Packs with more objects than this are refused.
const kObjectPackImportMaxComponents = 5000;

/// Packs whose files add up to more than this are refused.
const kObjectPackImportMaxUnpackedBytes = 256 * 1024 * 1024;

/// Why a name can't be used.
enum ObjectNameProblem { empty, tooLong, invalidCharacters, reserved, taken }

final _invalidNameCharacters = RegExp(r'[\\/:*?"<>|\x00-\x1F]');

/// Whether [value] can name an object, category or pack: not empty, not
/// too long, no path or control characters, not `.` or `..`, and not
/// containing the category separator (see [kObjectCategorySeparator]).
/// [taken] are names already in use, compared without case.
ObjectNameProblem? validateObjectName(
  String value, {
  Iterable<String> taken = const [],
}) {
  final name = value.trim();
  if (name.isEmpty) return ObjectNameProblem.empty;
  if (name.length > kObjectNameMaxLength) return ObjectNameProblem.tooLong;
  if (_invalidNameCharacters.hasMatch(name) ||
      name.contains(kObjectCategorySeparator.trim())) {
    return ObjectNameProblem.invalidCharacters;
  }
  if (name == '.' || name == '..' || name.endsWith('.')) {
    return ObjectNameProblem.reserved;
  }
  final lower = name.toLowerCase();
  if (taken.any((other) => other.trim().toLowerCase() == lower)) {
    return ObjectNameProblem.taken;
  }
  return null;
}

/// The component key of an object: `"Category — Name"`, or the name alone.
String objectKey(String name, [String? category]) {
  final trimmed = category?.trim();
  return trimmed == null || trimmed.isEmpty
      ? name.trim()
      : '$trimmed$kObjectCategorySeparator${name.trim()}';
}

/// [base] if it is not in [taken] (compared without case), else
/// "[base] (2)", "[base] (3)" and so on.
String uniqueObjectName(String base, Iterable<String> taken) {
  final used = {for (final name in taken) name.trim().toLowerCase()};
  final trimmed = base.trim();
  if (!used.contains(trimmed.toLowerCase())) return trimmed;
  for (var i = 2; ; i++) {
    final candidate = '$trimmed ($i)';
    if (!used.contains(candidate.toLowerCase())) return candidate;
  }
}

/// One pack of the user's pack storage, whether it has objects or not.
@immutable
class PersonalPack {
  const PersonalPack({required this.id, required this.data});

  /// The file name in the pack storage, which never changes when the pack
  /// is renamed.
  final String id;
  final NoteData data;

  /// The core pack is the app's own; it is listed but never changed here.
  bool get isCore => id == kCorePackFileName;
  bool get editable => !isCore;

  String get name => getPackDisplayName(data, id);
  FileMetadata? get metadata => data.getMetadata();
  List<String> get objectKeys => data.getComponents().toList();
  int get objectCount => objectKeys.length;
  List<String> get categories => [
    ...{for (final key in objectKeys) ?splitObjectName(key).category},
  ];
}

/// Why an import was refused.
enum ObjectPackImportProblem {
  tooLarge,
  notAnArchive,
  notAPack,
  unsafePaths,
  malformedObjects,
  tooManyObjects,
}

/// The result of checking a file before it is imported: the pack, or why
/// it can't be imported.
@immutable
class ObjectPackImportCheck {
  const ObjectPackImportCheck.ok(NoteData this.pack) : problem = null;
  const ObjectPackImportCheck.refused(ObjectPackImportProblem this.problem)
    : pack = null;

  final NoteData? pack;
  final ObjectPackImportProblem? problem;

  /// The pack's license, only when every object names the same one in its
  /// own source field.
  String get license {
    final pack = this.pack;
    if (pack == null) return '';
    final origins = {
      for (final item in pack.getNamedComponents())
        ObjectPackOrigin.of(item.item)?.license ?? '',
    };
    return origins.length == 1 ? origins.first : '';
  }
}

/// Checks [bytes] before they are imported as an object pack. Nothing is
/// written, so a refused file can't damage installed packs.
bool _unsafePath(String path) {
  final name = path.replaceAll('\\', '/');
  return name.startsWith('/') ||
      RegExp(r'^[A-Za-z]:').hasMatch(name) ||
      name.split('/').contains('..');
}

ObjectPackImportCheck checkObjectPackImport(Uint8List bytes) {
  if (bytes.length > kObjectPackImportMaxBytes) {
    return const .refused(.tooLarge);
  }
  // Names are checked in the raw ZIP first, before anything unpacks them.
  try {
    for (final file in ZipDecoder().decodeBytes(bytes).files) {
      if (_unsafePath(file.name)) return const .refused(.unsafePaths);
    }
  } catch (_) {
    // Not a ZIP; reading it as a pack below says why.
  }
  final NoteData pack;
  try {
    pack = NoteData.fromData(bytes);
  } catch (_) {
    return const .refused(.notAnArchive);
  }
  final FileMetadata? metadata;
  try {
    metadata = pack.getMetadata();
  } catch (_) {
    return const .refused(.notAnArchive);
  }
  if (metadata == null) return const .refused(.notAnArchive);
  if (metadata.type != NoteFileType.pack) return const .refused(.notAPack);
  var unpacked = 0;
  for (final file in pack.archive.files) {
    if (_unsafePath(file.name)) return const .refused(.unsafePaths);
    unpacked += file.size;
    if (unpacked > kObjectPackImportMaxUnpackedBytes) {
      return const .refused(.tooLarge);
    }
  }
  final keys = pack.getComponents().toList();
  if (keys.length > kObjectPackImportMaxComponents) {
    return const .refused(.tooManyObjects);
  }
  for (final key in keys) {
    if (key.split('/').contains('..')) return const .refused(.unsafePaths);
    if (pack.getComponent(key) == null) {
      return const .refused(.malformedObjects);
    }
  }
  return ObjectPackImportCheck.ok(pack);
}

/// Creates, changes and removes the user's packs and objects. Everything is
/// stored in the existing pack storage as native `.bfly` packs, through
/// [ButterflyFileSystem]; there is no second store.
///
/// Drawings are never touched: placed objects are independent copies.
class ObjectPackManager {
  ObjectPackManager(this.fileSystem);

  final ButterflyFileSystem fileSystem;

  PackFileSystem get _system => fileSystem.buildDefaultPackSystem();

  /// Every pack in the user's pack storage, empty ones included, by name.
  Future<List<PersonalPack>> listPacks() async {
    final system = _system;
    await system.initialize();
    final files = await system.getFiles();
    final packs = [
      for (final file in files)
        if (file.data case final data?)
          PersonalPack(id: file.pathWithoutLeadingSlash, data: data),
    ];
    packs.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return packs;
  }

  /// The packs objects can be saved to: every pack but the core pack.
  Future<List<PersonalPack>> listEditablePacks() async => [
    for (final pack in await listPacks())
      if (pack.editable) pack,
  ];

  Future<PersonalPack?> getPack(String id) async {
    final system = _system;
    await system.initialize();
    final data = await system.getFile(id);
    return data == null ? null : PersonalPack(id: id, data: data);
  }

  void _changed() => objectLibraryChanges.value++;

  static final _hasObjects = Expando<(int, bool)>('hasEditableObjects');

  /// Whether any pack the user can change has an object, so a selection
  /// can replace one. Cached until the library changes.
  Future<bool> hasEditableObjects() async {
    final version = objectLibraryChanges.value;
    if (_hasObjects[fileSystem] case (final cached, final has)
        when cached == version) {
      return has;
    }
    final has = (await listEditablePacks()).any((p) => p.objectCount > 0);
    _hasObjects[fileSystem] = (version, has);
    return has;
  }

  Future<String> _availableFileName(String name) async {
    final system = _system;
    await system.initialize();
    var base = name.trim().replaceAll(_invalidNameCharacters, '_');
    if (base.isEmpty) base = 'pack';
    return (await system.findAvailableKey('$base.bfly'))
        .replaceFirst(RegExp(r'^\.?/'), '');
  }

  Future<PersonalPack> _write(String id, NoteData data) async {
    final system = _system;
    await system.initialize();
    await system.updateFile(id, data);
    _changed();
    return PersonalPack(id: id, data: data);
  }

  Future<PersonalPack> _requireEditable(String id) async {
    final pack = await getPack(id);
    if (pack == null) throw StateError('The pack $id does not exist');
    if (!pack.editable) throw StateError('The pack $id is protected');
    return pack;
  }

  /// Creates an empty pack with the existing pack defaults. The file name
  /// is new, so no pack is replaced.
  Future<PersonalPack> createPack({
    required String name,
    String description = '',
    String author = '',
  }) async {
    var data = DocumentDefaults.createPack();
    data = data.setMetadata(
      data.getMetadata()!.copyWith(
        name: name.trim(),
        description: description.trim(),
        author: author.trim(),
      ),
    );
    return _createWithUniqueFile(name, data);
  }

  Future<PersonalPack> _createWithUniqueFile(String name, NoteData data) async {
    final id = await _availableFileName(name);
    final system = _system;
    await system.updateFile(id, data);
    _changed();
    return PersonalPack(id: id, data: data);
  }

  /// Changes the shown name, description and author. The file keeps its
  /// name, so favorites and history of its objects stay.
  Future<PersonalPack> updatePackInfo(
    String id, {
    required String name,
    String? description,
    String? author,
  }) async {
    final pack = await _requireEditable(id);
    final metadata = pack.data.getMetadata()!;
    return _write(
      id,
      pack.data.setMetadata(
        metadata.copyWith(
          name: name.trim(),
          description: description?.trim() ?? metadata.description,
          author: author?.trim() ?? metadata.author,
          updatedAt: DateTime.now().toUtc(),
        ),
      ),
    );
  }

  /// A copy of [id] under a new unique name and file. Favorites and
  /// history are not copied: the copy is a new pack.
  Future<PersonalPack> duplicatePack(String id, {String? name}) async {
    final pack = await _requireEditable(id);
    final names = (await listPacks()).map((p) => p.name);
    final newName = name ?? uniqueObjectName(pack.name, names);
    // Through bytes, so the copy shares nothing with the original.
    var copy = NoteData.fromData(pack.data.exportAsBytes());
    copy = copy.setMetadata(
      copy.getMetadata()!.copyWith(
        name: newName,
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    return _createWithUniqueFile(newName, copy);
  }

  /// Deletes the pack [id] and forgets its favorites, history and display
  /// preferences. Placed objects stay in drawings.
  Future<void> deletePack(String id) async {
    await _requireEditable(id);
    final system = _system;
    await system.deleteFile(id);
    await forgetPack(id);
    _changed();
  }

  /// Adds a new pack from [data] (an import) as [name], never replacing
  /// another pack.
  Future<PersonalPack> addPack(NoteData data, {required String name}) {
    final metadata = data.getMetadata();
    final named = metadata == null
        ? data
        : data.setMetadata(metadata.copyWith(name: name.trim()));
    return _createWithUniqueFile(name, named);
  }

  /// Saves [component] as a new object [key] of [packId]. Refuses to
  /// replace an object that exists.
  Future<void> saveObject(
    String packId,
    String key,
    ButterflyComponent component,
  ) async {
    final pack = await _requireEditable(packId);
    if (pack.objectKeys.contains(key)) {
      throw StateError('An object named $key already exists');
    }
    await _write(packId, pack.data.setComponent(key, component));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kObjectLastSavePackKey, packId);
    await prefs.setString(
      kObjectLastSaveCategoryKey,
      splitObjectName(key).category ?? '',
    );
  }

  /// Renames the object [key] to [newKey] (which also changes its
  /// category), keeping its artwork, preview, favorite and history.
  Future<void> renameObject(String packId, String key, String newKey) async {
    if (key == newKey) return;
    final pack = await _requireEditable(packId);
    final component = pack.data.getComponent(key);
    if (component == null) throw StateError('No object $key');
    if (pack.objectKeys.contains(newKey)) {
      throw StateError('An object named $newKey already exists');
    }
    await _write(
      packId,
      pack.data.removeComponent(key).setComponent(newKey, component),
    );
    await migrateObjectReferences(renamed: {'$packId|$key': '$packId|$newKey'});
  }

  /// A copy of the object under a free name in the same pack, with its own
  /// identity: no favorite or history comes with it. Returns the new key.
  Future<String> duplicateObject(String packId, String key) async {
    final pack = await _requireEditable(packId);
    final component = pack.data.getComponent(key);
    if (component == null) throw StateError('No object $key');
    final (:category, :name) = splitObjectName(key);
    final names = {
      for (final other in pack.objectKeys)
        if (splitObjectName(other).category == category)
          splitObjectName(other).name,
    };
    final newKey = objectKey(uniqueObjectName(name, names), category);
    await _write(packId, pack.data.setComponent(newKey, component));
    return newKey;
  }

  /// Deletes the object and forgets its favorite and history. Placed
  /// copies stay in drawings.
  Future<void> deleteObject(String packId, String key) async {
    final pack = await _requireEditable(packId);
    await _write(packId, pack.data.removeComponent(key));
    await migrateObjectReferences(removed: {'$packId|$key'});
  }

  /// Copies the object into [targetPackId]; a name already used there gets
  /// a number. The original stays. Returns the key in the target pack.
  Future<String> copyObjectToPack(
    String packId,
    String key,
    String targetPackId,
  ) async {
    final source = await getPack(packId);
    final component = source?.data.getComponent(key);
    if (component == null) throw StateError('No object $key');
    final target = await _requireEditable(targetPackId);
    final (:category, :name) = splitObjectName(key);
    final names = {
      for (final other in target.objectKeys)
        if (splitObjectName(other).category == category)
          splitObjectName(other).name,
    };
    final newKey = objectKey(uniqueObjectName(name, names), category);
    await _write(targetPackId, target.data.setComponent(newKey, component));
    // Read it back, so a failed write is never reported as done.
    final written = await getPack(targetPackId);
    if (written?.data.getComponent(newKey) == null) {
      throw StateError('The copy was not saved');
    }
    return newKey;
  }

  /// Replaces the artwork and preview of the object [key]. Its key, and so
  /// its name, category, favorite and history, stay. Copies already placed
  /// in drawings don't change.
  Future<void> replaceObject(
    String packId,
    String key,
    ButterflyComponent component,
  ) async {
    final pack = await _requireEditable(packId);
    if (pack.data.getComponent(key) == null) {
      throw StateError('No object $key');
    }
    await _write(packId, pack.data.setComponent(key, component));
  }
}

/// Moves or drops favorites and history after objects were renamed or
/// deleted. Ids are `<packId>|<key>`.
Future<void> migrateObjectReferences({
  Map<String, String> renamed = const {},
  Set<String> removed = const {},
}) async {
  if (renamed.isEmpty && removed.isEmpty) return;
  final favorites = await ObjectFavorites.load();
  await favorites.replaceFavorites([
    for (final id in favorites.favorites)
      if (!removed.contains(id)) renamed[id] ?? id,
  ]);
  await ObjectHistory.migrate(renamed: renamed, removed: removed);
}

/// Forgets everything stored about the pack [packId]: favorites, history,
/// favorite and collapsed state, hidden state and collapsed categories.
Future<void> forgetPack(String packId) async {
  bool ofPack(String id) => id.startsWith('$packId|');
  final favorites = await ObjectFavorites.load();
  await favorites.replaceFavorites([
    for (final id in favorites.favorites)
      if (!ofPack(id)) id,
  ]);
  await favorites.replaceFavoritePacks([
    for (final id in favorites.favoritePacks)
      if (id != packId) id,
  ]);
  await favorites.setCollapsed(favorites.collapsed.where((id) => id != packId));
  final settings = await ObjectLibrarySettings.load();
  await settings
      .copyWith(
        hiddenPacks: settings.hiddenPacks.where((id) => id != packId).toList(),
        collapsedCategories: settings.collapsedCategories
            .where((id) => !ofPack(id))
            .toList(),
      )
      .save(settings);
  await ObjectHistory.forget(ofPack);
}
