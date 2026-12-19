import 'package:butterfly/services/recently_deleted.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Files as a set of paths; moves keep the content string.
class _MemoryBackend implements TrashBackend {
  final files = <String, String>{};
  final folders = <String>{};

  @override
  Future<void> createFolder(String path) async => folders.add(path);

  @override
  Future<void> delete(String path) async => files.remove(path);

  @override
  Future<bool> exists(String path) async =>
      files.containsKey(path) || folders.contains(path);

  @override
  Future<void> move(String from, String to) async {
    files[to] = files.remove(from)!;
  }
}

void main() {
  late _MemoryBackend backend;
  late DateTime now;
  late RecentlyDeletedStore store;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    backend = _MemoryBackend()..files['/sketches/House.bfly'] = 'house';
    now = DateTime.utc(2026, 11, 1);
    store = RecentlyDeletedStore(backend, clock: () => now);
  });

  test('deleting moves a drawing to Recently deleted', () async {
    final entry = await store.trash('/sketches/House.bfly');
    expect(backend.files.containsKey('/sketches/House.bfly'), isFalse);
    expect(backend.files[entry.trashPath], 'house');
    expect(entry.trashPath, startsWith(kRecentlyDeletedFolder));
    final entries = await store.entries();
    expect(entries.single.originalPath, '/sketches/House.bfly');
    expect(entries.single.name, 'House');
  });

  test('restore puts it back where it was', () async {
    final entry = await store.trash('/sketches/House.bfly');
    final restored = await store.restore(entry);
    expect(restored, '/sketches/House.bfly');
    expect(backend.files['/sketches/House.bfly'], 'house');
    expect(await store.entries(), isEmpty);
  });

  test('restore picks a free name when the place is taken', () async {
    final entry = await store.trash('/sketches/House.bfly');
    backend.files['/sketches/House.bfly'] = 'new house';
    final restored = await store.restore(entry);
    expect(restored, '/sketches/House (2).bfly');
    expect(backend.files['/sketches/House.bfly'], 'new house');
    expect(backend.files['/sketches/House (2).bfly'], 'house');
  });

  test('drawings older than 30 days are purged; newer ones stay', () async {
    backend.files['/Fresh.bfly'] = 'fresh';
    final old = await store.trash('/sketches/House.bfly');
    now = now.add(const Duration(days: 20));
    final fresh = await store.trash('/Fresh.bfly');
    now = now.add(const Duration(days: 11));
    expect(await store.purgeExpired(), 1);
    expect(backend.files.containsKey(old.trashPath), isFalse);
    expect(backend.files[fresh.trashPath], 'fresh');
    expect((await store.entries()).single.trashPath, fresh.trashPath);
  });

  test('delete forever and empty remove the files', () async {
    backend.files['/B.bfly'] = 'b';
    final a = await store.trash('/sketches/House.bfly');
    await store.trash('/B.bfly');
    await store.deleteForever(a);
    expect(backend.files.containsKey(a.trashPath), isFalse);
    expect((await store.entries()).length, 1);
    await store.empty();
    expect(backend.files, isEmpty);
    expect(await store.entries(), isEmpty);
  });
}
