import 'dart:convert';

import 'package:butterfly/api/file_system.dart';
import 'package:lw_file_system/lw_file_system.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Folder in the local drawing storage that holds deleted drawings. The file
/// browser and the gallery hide it.
const kRecentlyDeletedFolder = '/.recently-deleted';

/// Days a drawing stays in Recently Deleted before it is removed for good.
const kRecentlyDeletedDays = 30;

/// One drawing in Recently Deleted.
class DeletedDrawing {
  const DeletedDrawing({
    required this.trashPath,
    required this.originalPath,
    required this.deletedAt,
  });

  factory DeletedDrawing.fromJson(Map<String, dynamic> json) => DeletedDrawing(
    trashPath: json['trash'] as String,
    originalPath: json['original'] as String,
    deletedAt: DateTime.parse(json['deletedAt'] as String),
  );

  final String trashPath;
  final String originalPath;
  final DateTime deletedAt;

  String get name {
    final file = originalPath.split('/').last;
    final dot = file.lastIndexOf('.');
    return dot > 0 ? file.substring(0, dot) : file;
  }

  Map<String, dynamic> toJson() => {
    'trash': trashPath,
    'original': originalPath,
    'deletedAt': deletedAt.toUtc().toIso8601String(),
  };
}

/// File operations Recently Deleted needs; [DocumentTrashBackend] is the
/// real one, tests use an in-memory one.
abstract class TrashBackend {
  Future<bool> exists(String path);
  Future<void> createFolder(String path);
  Future<void> move(String from, String to);
  Future<void> delete(String path);
}

class DocumentTrashBackend implements TrashBackend {
  DocumentTrashBackend(this.fileSystem);

  final DocumentFileSystem fileSystem;

  @override
  Future<bool> exists(String path) => fileSystem.hasAsset(path);

  @override
  Future<void> createFolder(String path) async {
    if (!await fileSystem.hasAsset(path)) {
      await fileSystem.createDirectory(path);
    }
  }

  @override
  Future<void> move(String from, String to) async {
    await fileSystem.moveAsset(from, to);
  }

  @override
  Future<void> delete(String path) => fileSystem.deleteAsset(path);
}

/// Moves deleted drawings aside instead of removing them, restores them to
/// where they were and purges them after [kRecentlyDeletedDays].
///
/// The list of deleted drawings (with their original places) is kept in
/// shared preferences under [prefsKey].
class RecentlyDeletedStore {
  RecentlyDeletedStore(this.backend, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static const prefsKey = 'linewild.recentlyDeleted';

  final TrashBackend backend;
  final DateTime Function() _clock;

  Future<List<DeletedDrawing>> entries() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(prefsKey);
    if (raw == null) return [];
    try {
      final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      final entries = list.map(DeletedDrawing.fromJson).toList();
      entries.sort((a, b) => b.deletedAt.compareTo(a.deletedAt));
      return entries;
    } catch (_) {
      return [];
    }
  }

  Future<void> _save(List<DeletedDrawing> entries) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      prefsKey,
      jsonEncode(entries.map((e) => e.toJson()).toList()),
    );
  }

  /// Moves the drawing at [path] into Recently Deleted.
  Future<DeletedDrawing> trash(String path) async {
    await backend.createFolder(kRecentlyDeletedFolder);
    final now = _clock();
    final name = path.split('/').last;
    final trashPath =
        '$kRecentlyDeletedFolder/${now.microsecondsSinceEpoch}-$name';
    await backend.move(path, trashPath);
    final entry = DeletedDrawing(
      trashPath: trashPath,
      originalPath: path,
      deletedAt: now,
    );
    await _save([...await entries(), entry]);
    return entry;
  }

  /// Puts [entry] back where it was (with a free name if that is taken).
  Future<String> restore(DeletedDrawing entry) async {
    var target = entry.originalPath;
    if (await backend.exists(target)) {
      final dot = target.lastIndexOf('.');
      final stem = dot > 0 ? target.substring(0, dot) : target;
      final extension = dot > 0 ? target.substring(dot) : '';
      var i = 2;
      while (await backend.exists('$stem ($i)$extension')) {
        i++;
      }
      target = '$stem ($i)$extension';
    }
    final parent = target.substring(0, target.lastIndexOf('/'));
    if (parent.isNotEmpty) await backend.createFolder(parent);
    await backend.move(entry.trashPath, target);
    await _remove(entry);
    return target;
  }

  /// Removes [entry] for good.
  Future<void> deleteForever(DeletedDrawing entry) async {
    if (await backend.exists(entry.trashPath)) {
      await backend.delete(entry.trashPath);
    }
    await _remove(entry);
  }

  /// Empties Recently Deleted.
  Future<void> empty() async {
    for (final entry in await entries()) {
      await deleteForever(entry);
    }
  }

  /// Removes drawings deleted more than [kRecentlyDeletedDays] ago. Returns
  /// how many were removed. Runs on start.
  Future<int> purgeExpired() async {
    final limit = _clock().subtract(const Duration(days: kRecentlyDeletedDays));
    var removed = 0;
    for (final entry in await entries()) {
      if (entry.deletedAt.isBefore(limit)) {
        await deleteForever(entry);
        removed++;
      }
    }
    return removed;
  }

  Future<void> _remove(DeletedDrawing entry) async {
    final rest = (await entries())
        .where((e) => e.trashPath != entry.trashPath)
        .toList();
    await _save(rest);
  }
}

/// Whether [location] is inside Recently Deleted (hidden from browsing).
bool isInRecentlyDeleted(AssetLocation location) =>
    location.path == kRecentlyDeletedFolder ||
    location.path.startsWith('$kRecentlyDeletedFolder/') ||
    '/${location.pathWithoutLeadingSlash}'.startsWith(kRecentlyDeletedFolder);
