import 'package:flutter/foundation.dart';

import 'object_favorites.dart';
import 'object_history.dart';
import 'object_library_settings.dart';
import 'object_search.dart';
import 'object_store.dart';

/// Which packs the library shows.
@immutable
class ObjectPackFilter {
  const ObjectPackFilter._(this.kind, [this.packId]);

  static const all = ObjectPackFilter._(ObjectPackFilterKind.all);
  static const bundled = ObjectPackFilter._(ObjectPackFilterKind.bundled);

  /// The user's packs and the core pack.
  static const installed = ObjectPackFilter._(ObjectPackFilterKind.installed);
  const ObjectPackFilter.pack(String id) : this._(.pack, id);

  final ObjectPackFilterKind kind;
  final String? packId;

  bool accepts(ObjectPack pack) => switch (kind) {
    .all => true,
    .bundled => pack.source == .bundled,
    .installed => pack.source != .bundled,
    .pack => pack.id == packId,
  };

  @override
  bool operator ==(Object other) =>
      other is ObjectPackFilter && other.kind == kind && other.packId == packId;

  @override
  int get hashCode => Object.hash(kind, packId);
}

enum ObjectPackFilterKind { all, bundled, installed, pack }

/// The category filter value for objects without a category.
const kUncategorizedFilter = '';

/// What the user is looking for. None of it is stored.
@immutable
class ObjectBrowseFilter {
  const ObjectBrowseFilter({
    this.query = '',
    this.category,
    this.pack = ObjectPackFilter.all,
    this.favoritesOnly = false,
  });

  /// The normalized search text.
  final String query;

  /// One category, [kUncategorizedFilter], or null for all.
  final String? category;
  final ObjectPackFilter pack;
  final bool favoritesOnly;

  /// Whether a filter other than the search is set.
  bool get hasFilters =>
      category != null || pack != ObjectPackFilter.all || favoritesOnly;

  /// Whether anything narrows the library.
  bool get isActive => query.isNotEmpty || hasFilters;

  ObjectBrowseFilter copyWith({
    String? query,
    String? Function()? category,
    ObjectPackFilter? pack,
    bool? favoritesOnly,
  }) => ObjectBrowseFilter(
    query: query ?? this.query,
    category: category == null ? this.category : category(),
    pack: pack ?? this.pack,
    favoritesOnly: favoritesOnly ?? this.favoritesOnly,
  );
}

/// The objects of one category of a pack (or its objects without one).
class ObjectGroup {
  const ObjectGroup(this.category, this.entries, this.total);

  /// Null for the objects without a category.
  final String? category;
  final List<ObjectEntry> entries;

  /// How many objects the category has without any filter.
  final int total;
}

/// The matching objects of one pack.
class ObjectPackResult {
  const ObjectPackResult(this.pack, this.groups, this.matched);

  final ObjectPack pack;
  final List<ObjectGroup> groups;

  /// How many objects of the pack match.
  final int matched;
}

/// The library after the filters.
class ObjectBrowseResult {
  const ObjectBrowseResult({
    required this.packs,
    required this.total,
    required this.categories,
    required this.hasUncategorized,
  });

  final List<ObjectPackResult> packs;

  /// How many different objects match. Favorites and Recent are not counted
  /// again.
  final int total;

  /// The categories of the shown packs, in first-seen order, for the
  /// category filter.
  final List<String> categories;
  final bool hasUncategorized;
}

/// Filters, groups and orders the objects of [packs] (already in pack order
/// and without hidden packs).
///
/// Packs keep their order and objects their category; inside a category,
/// objects follow [sort]. While searching with the authored order, objects
/// and packs are ordered by relevance (see [ObjectSearchIndex.rank]); ties
/// keep the authored order, so the result never changes between runs.
ObjectBrowseResult browseObjects(
  List<ObjectPack> packs, {
  required ObjectBrowseFilter filter,
  required ObjectSort sort,
  ObjectFavorites favorites = const ObjectFavorites(),
  ObjectHistory history = const ObjectHistory(),
}) {
  final categories = <String>{};
  var hasUncategorized = false;
  final results = <(int, int, ObjectPackResult)>[];
  var total = 0;
  final favoriteIds = filter.favoritesOnly ? favorites.favorites.toSet() : null;
  final byRelevance = filter.query.isNotEmpty && sort == ObjectSort.authored;
  for (final (packIndex, pack) in packs.indexed) {
    if (!filter.pack.accepts(pack)) continue;
    final groups = <String?, List<(int, int, ObjectEntry)>>{};
    final totals = <String?, int>{};
    for (final (index, entry) in pack.objects.indexed) {
      final category = entry.category;
      totals[category] = (totals[category] ?? 0) + 1;
      if (category == null) {
        hasUncategorized = true;
      } else {
        categories.add(category);
      }
      if (filter.category case final wanted?
          when (category ?? kUncategorizedFilter) != wanted) {
        continue;
      }
      if (favoriteIds != null && !favoriteIds.contains(entry.favoriteId)) {
        continue;
      }
      final rank = objectSearchRank(entry, filter.query);
      if (rank == null) continue;
      (groups[category] ??= []).add((rank, index, entry));
    }
    if (groups.isEmpty) continue;
    final ordered = [
      for (final MapEntry(key: category, value: items) in groups.entries)
        (
          items.map((e) => e.$1).reduce((a, b) => a < b ? a : b),
          category,
          _sorted(items, sort, history, byRelevance),
        ),
    ];
    // Objects without a category come first; while searching, the
    // categories follow their best match.
    mergeSort(
      ordered,
      compare: (a, b) {
        if ((a.$2 == null) != (b.$2 == null)) return a.$2 == null ? -1 : 1;
        return byRelevance ? a.$1.compareTo(b.$1) : 0;
      },
    );
    final matched = ordered.fold(0, (sum, e) => sum + e.$3.length);
    total += matched;
    results.add((
      ordered.map((e) => e.$1).reduce((a, b) => a < b ? a : b),
      packIndex,
      ObjectPackResult(pack, [
        for (final (_, category, entries) in ordered)
          ObjectGroup(category, entries, totals[category] ?? entries.length),
      ], matched),
    ));
  }
  if (byRelevance) {
    mergeSort(results, compare: (a, b) => a.$1.compareTo(b.$1));
  }
  return ObjectBrowseResult(
    packs: [for (final (_, _, result) in results) result],
    total: total,
    categories: categories.toList(),
    hasUncategorized: hasUncategorized,
  );
}

List<ObjectEntry> _sorted(
  List<(int, int, ObjectEntry)> items,
  ObjectSort sort,
  ObjectHistory history,
  bool byRelevance,
) {
  int compare((int, int, ObjectEntry) a, (int, int, ObjectEntry) b) {
    final result = switch (sort) {
      .authored => byRelevance ? a.$1.compareTo(b.$1) : 0,
      .nameAscending => _byName(a.$3, b.$3),
      .nameDescending => _byName(b.$3, a.$3),
      .mostUsed =>
        history
            .usageOf(b.$3.favoriteId)
            .compareTo(history.usageOf(a.$3.favoriteId)),
      .recentlyUsed => (history.lastUsed[b.$3.favoriteId] ?? 0).compareTo(
        history.lastUsed[a.$3.favoriteId] ?? 0,
      ),
    };
    // Ties keep the authored order.
    return result != 0 ? result : a.$2.compareTo(b.$2);
  }

  return [
    for (final item in [...items]..sort(compare)) item.$3,
  ];
}

int _byName(ObjectEntry a, ObjectEntry b) =>
    a.name.toLowerCase().compareTo(b.name.toLowerCase());
