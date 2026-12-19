import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'object_library_settings.dart';
import 'object_store.dart';

/// Favorite objects, stored as `<packId>|<key>`.
const kObjectFavoritesKey = 'amaze.objects.favorites';

/// Ids of the favorite packs.
const kObjectFavoritePacksKey = 'amaze.objects.favoritePacks';

/// Ids of the collapsed packs.
const kObjectCollapsedKey = 'amaze.objects.collapsed';

/// The object library's favorites and collapsed packs.
///
/// Each change stores the changed list in the shared preferences and returns
/// the new state. If the preferences don't take it, the stored list is put
/// back as it was and an [ObjectPreferencesWriteException] is thrown, so the
/// caller keeps the old state and can tell the user.
@immutable
class ObjectFavorites {
  const ObjectFavorites({
    this.favorites = const [],
    this.favoritePacks = const [],
    this.collapsed = const [],
  });

  /// Favorite objects as `<packId>|<key>`, oldest first.
  final List<String> favorites;
  final List<String> favoritePacks;
  final List<String> collapsed;

  static Future<ObjectFavorites> load() async {
    final prefs = await SharedPreferences.getInstance();
    return ObjectFavorites(
      favorites: prefs.getStringList(kObjectFavoritesKey) ?? const [],
      favoritePacks: prefs.getStringList(kObjectFavoritePacksKey) ?? const [],
      collapsed: prefs.getStringList(kObjectCollapsedKey) ?? const [],
    );
  }

  bool isFavorite(ObjectEntry entry) => favorites.contains(entry.favoriteId);
  bool isFavoritePack(String packId) => favoritePacks.contains(packId);
  bool isCollapsed(String packId) => collapsed.contains(packId);

  /// The favorite objects that still exist in [packs], in favorite order.
  List<ObjectEntry> resolve(Iterable<ObjectPack> packs) {
    final entries = {
      for (final pack in packs)
        for (final entry in pack.objects) entry.favoriteId: entry,
    };
    return favorites.map((id) => entries[id]).nonNulls.toList();
  }

  Future<ObjectFavorites> toggleFavorite(ObjectEntry entry) async {
    final next = _toggled(favorites, entry.favoriteId);
    await _store(kObjectFavoritesKey, next, favorites);
    return _copyWith(favorites: next);
  }

  Future<ObjectFavorites> toggleFavoritePack(String packId) async {
    final next = _toggled(favoritePacks, packId);
    await _store(kObjectFavoritePacksKey, next, favoritePacks);
    return _copyWith(favoritePacks: next);
  }

  Future<ObjectFavorites> toggleCollapsed(String packId) async {
    final next = _toggled(collapsed, packId);
    await _store(kObjectCollapsedKey, next, collapsed);
    return _copyWith(collapsed: next);
  }

  /// Collapses exactly [packIds].
  Future<ObjectFavorites> setCollapsed(Iterable<String> packIds) async {
    final next = packIds.toSet().toList();
    await _store(kObjectCollapsedKey, next, collapsed);
    return _copyWith(collapsed: next);
  }

  /// Stores exactly [ids] as the favorite objects, in this order.
  Future<ObjectFavorites> replaceFavorites(Iterable<String> ids) async {
    final next = ids.toSet().toList();
    await _store(kObjectFavoritesKey, next, favorites);
    return _copyWith(favorites: next);
  }

  /// Stores exactly [ids] as the favorite packs.
  Future<ObjectFavorites> replaceFavoritePacks(Iterable<String> ids) async {
    final next = ids.toSet().toList();
    await _store(kObjectFavoritePacksKey, next, favoritePacks);
    return _copyWith(favoritePacks: next);
  }

  /// Removes every favorite object and pack.
  Future<ObjectFavorites> clearFavorites() async {
    await _store(kObjectFavoritesKey, const [], favorites);
    await _store(kObjectFavoritePacksKey, const [], favoritePacks);
    return _copyWith(favorites: const [], favoritePacks: const []);
  }

  ObjectFavorites _copyWith({
    List<String>? favorites,
    List<String>? favoritePacks,
    List<String>? collapsed,
  }) => ObjectFavorites(
    favorites: favorites ?? this.favorites,
    favoritePacks: favoritePacks ?? this.favoritePacks,
    collapsed: collapsed ?? this.collapsed,
  );

  static List<String> _toggled(List<String> list, String value) =>
      list.contains(value)
      ? list.where((e) => e != value).toList()
      : [...list, value];

  /// Replaces the shared preferences write, so tests can make it fail.
  @visibleForTesting
  static Future<bool> Function(String key, List<String> value)? debugWrite;

  static Future<void> _store(
    String key,
    List<String> value,
    List<String> previous,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final write = debugWrite ?? prefs.setStringList;
    if (await write(key, value)) return;
    // The preferences may already hold the new list in memory; put the old
    // one back so what is stored matches what the library shows.
    try {
      await prefs.setStringList(key, previous);
    } catch (_) {}
    throw ObjectPreferencesWriteException(key);
  }
}
