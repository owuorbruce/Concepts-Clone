import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'object_favorites.dart';

/// How big the tiles of the object library are.
enum ObjectDensity {
  compact(minWidth: 72, height: 96),
  standard(minWidth: 80, height: 112),
  large(minWidth: 112, height: 148);

  const ObjectDensity({required this.minWidth, required this.height});

  /// The smallest tile width; the grid fits as many columns as it can.
  final double minWidth;
  final double height;
}

/// How objects are ordered inside each pack and category.
enum ObjectSort {
  /// The order of the pack, as its author made it.
  authored,
  nameAscending,
  nameDescending,
  mostUsed,
  recentlyUsed,
}

/// The unit for physical sizes in the object info.
enum ObjectLengthUnit { millimeters, centimeters, meters, inches, feetInches }

const kObjectDensityKey = 'amaze.objects.density';
const kObjectSortKey = 'amaze.objects.sort';
const kObjectUnitKey = 'amaze.objects.unit';
const kObjectHiddenPacksKey = 'amaze.objects.hiddenPacks';

/// Collapsed categories as `<packId>|<category>`.
const kObjectCollapsedCategoriesKey = 'amaze.objects.collapsedCategories';
const kObjectShowRecentKey = 'amaze.objects.showRecent';
const kObjectShowFrequentKey = 'amaze.objects.showFrequent';

/// Every key "Reset library preferences" clears. Favorites and the
/// placement history have their own resets.
const kObjectLibraryPreferenceKeys = [
  kObjectDensityKey,
  kObjectSortKey,
  kObjectUnitKey,
  kObjectHiddenPacksKey,
  kObjectCollapsedCategoriesKey,
  kObjectShowRecentKey,
  kObjectShowFrequentKey,
  kObjectCollapsedKey,
];

/// Thrown when the shared preferences did not take a change.
class ObjectPreferencesWriteException implements Exception {
  const ObjectPreferencesWriteException(this.key);

  final String key;

  @override
  String toString() => 'Could not save $key';
}

/// The display preferences of the object library.
///
/// Search text and the packs a search opens are never stored.
@immutable
class ObjectLibrarySettings {
  const ObjectLibrarySettings({
    this.density = ObjectDensity.standard,
    this.sort = ObjectSort.authored,
    this.unit = ObjectLengthUnit.centimeters,
    this.hiddenPacks = const [],
    this.collapsedCategories = const [],
    this.showRecent = true,
    this.showFrequent = false,
  });

  final ObjectDensity density;
  final ObjectSort sort;
  final ObjectLengthUnit unit;

  /// Ids of packs left out of the library. Nothing is deleted; their
  /// favorites and history stay.
  final List<String> hiddenPacks;

  /// Collapsed categories as `<packId>|<category>`.
  final List<String> collapsedCategories;
  final bool showRecent, showFrequent;

  static String categoryId(String packId, String category) =>
      '$packId|$category';

  bool isHidden(String packId) => hiddenPacks.contains(packId);
  bool isCategoryCollapsed(String packId, String category) =>
      collapsedCategories.contains(categoryId(packId, category));

  /// Loads the stored preferences. A missing or unknown value falls back to
  /// its default, so a broken value never stops the library from opening.
  static Future<ObjectLibrarySettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    T read<T>(T Function() get, T fallback) {
      try {
        return get() ?? fallback;
      } catch (_) {
        return fallback;
      }
    }

    E byName<E extends Enum>(List<E> values, String key, E fallback) {
      final name = read<String?>(() => prefs.getString(key), null);
      return values.where((e) => e.name == name).firstOrNull ?? fallback;
    }

    const defaults = ObjectLibrarySettings();
    return ObjectLibrarySettings(
      density: byName(
        ObjectDensity.values,
        kObjectDensityKey,
        defaults.density,
      ),
      sort: byName(ObjectSort.values, kObjectSortKey, defaults.sort),
      unit: byName(ObjectLengthUnit.values, kObjectUnitKey, defaults.unit),
      hiddenPacks: read(
        () => prefs.getStringList(kObjectHiddenPacksKey) ?? const <String>[],
        const <String>[],
      ),
      collapsedCategories: read(
        () =>
            prefs.getStringList(kObjectCollapsedCategoriesKey) ??
            const <String>[],
        const <String>[],
      ),
      showRecent: read(
        () => prefs.getBool(kObjectShowRecentKey) ?? defaults.showRecent,
        defaults.showRecent,
      ),
      showFrequent: read(
        () => prefs.getBool(kObjectShowFrequentKey) ?? defaults.showFrequent,
        defaults.showFrequent,
      ),
    );
  }

  ObjectLibrarySettings copyWith({
    ObjectDensity? density,
    ObjectSort? sort,
    ObjectLengthUnit? unit,
    List<String>? hiddenPacks,
    List<String>? collapsedCategories,
    bool? showRecent,
    bool? showFrequent,
  }) => ObjectLibrarySettings(
    density: density ?? this.density,
    sort: sort ?? this.sort,
    unit: unit ?? this.unit,
    hiddenPacks: hiddenPacks ?? this.hiddenPacks,
    collapsedCategories: collapsedCategories ?? this.collapsedCategories,
    showRecent: showRecent ?? this.showRecent,
    showFrequent: showFrequent ?? this.showFrequent,
  );

  /// Stores the values that differ from [previous] (all when null). Throws
  /// [ObjectPreferencesWriteException] if one was not taken.
  Future<void> save([ObjectLibrarySettings? previous]) async {
    final prefs = await SharedPreferences.getInstance();
    final writes = <String, Future<bool>>{
      if (previous?.density != density)
        kObjectDensityKey: prefs.setString(kObjectDensityKey, density.name),
      if (previous?.sort != sort)
        kObjectSortKey: prefs.setString(kObjectSortKey, sort.name),
      if (previous?.unit != unit)
        kObjectUnitKey: prefs.setString(kObjectUnitKey, unit.name),
      if (!listEquals(previous?.hiddenPacks, hiddenPacks))
        kObjectHiddenPacksKey: prefs.setStringList(
          kObjectHiddenPacksKey,
          hiddenPacks,
        ),
      if (!listEquals(previous?.collapsedCategories, collapsedCategories))
        kObjectCollapsedCategoriesKey: prefs.setStringList(
          kObjectCollapsedCategoriesKey,
          collapsedCategories,
        ),
      if (previous?.showRecent != showRecent)
        kObjectShowRecentKey: prefs.setBool(kObjectShowRecentKey, showRecent),
      if (previous?.showFrequent != showFrequent)
        kObjectShowFrequentKey: prefs.setBool(
          kObjectShowFrequentKey,
          showFrequent,
        ),
    };
    final keys = writes.keys.toList();
    final results = await writes.values.wait;
    for (var i = 0; i < results.length; i++) {
      if (!results[i]) throw ObjectPreferencesWriteException(keys[i]);
    }
  }

  /// Removes every stored library preference (see
  /// [kObjectLibraryPreferenceKeys]). Drawings, packs, objects, favorites
  /// and the placement history are not touched.
  static Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in kObjectLibraryPreferenceKeys) {
      if (!await prefs.remove(key)) {
        throw ObjectPreferencesWriteException(key);
      }
    }
  }
}
