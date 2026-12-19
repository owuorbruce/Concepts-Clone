import '../search_text.dart';
import 'object_store.dart';

/// Words that mean the same object. Each group is a list of phrases; an
/// object whose name or category holds one phrase as whole words is also
/// found by the others. Add a group to teach the search a new synonym.
const kObjectAliasGroups = <List<String>>[
  ['sofa', 'couch', 'settee'],
  ['television', 'tv'],
  ['refrigerator', 'fridge'],
  ['vehicle', 'car', 'automobile'],
  ['wardrobe', 'closet'],
  ['bathroom', 'washroom', 'restroom'],
  ['stove', 'cooker', 'range'],
  ['bicycle', 'bike'],
  ['armchair', 'lounge chair'],
  ['bookshelf', 'bookcase'],
  ['air conditioner', 'ac'],
  ['electrical outlet', 'socket'],
  ['stairs', 'staircase'],
  ['dining table', 'dinner table'],
];

/// The normalized words of an object that the search looks at, made once
/// per entry.
class ObjectSearchIndex {
  ObjectSearchIndex._(this.name, this.nameWords, this.aliasWords, this.context);

  factory ObjectSearchIndex.of(ObjectEntry entry) => _cache[entry] ??=
      ObjectSearchIndex.build(entry, aliasGroups: kObjectAliasGroups);

  /// Builds the index of [entry] with [aliasGroups], without the cache.
  factory ObjectSearchIndex.build(
    ObjectEntry entry, {
    required List<List<String>> aliasGroups,
  }) {
    final name = normalizeSearch(entry.name);
    final category = normalizeSearch(entry.category ?? '');
    final own = ' $name $category ';
    final aliases = <String>{};
    for (final group in aliasGroups) {
      final phrases = group.map(normalizeSearch).toList();
      // Whole words only: "ac" must not match "rack" or "accent".
      if (!phrases.any((phrase) => own.contains(' $phrase '))) continue;
      for (final phrase in phrases) {
        aliases.addAll(_words(phrase));
      }
    }
    return ObjectSearchIndex._(name, _words(name), aliases.toList(), [
      ..._words(category),
      ..._words(normalizeSearch(entry.packName)),
    ]);
  }

  static final _cache = Expando<ObjectSearchIndex>('objectSearchIndex');

  /// The normalized name.
  final String name;
  final List<String> nameWords;

  /// The words of every alias of the object.
  final List<String> aliasWords;

  /// The words of the category and the pack name.
  final List<String> context;

  static List<String> _words(String text) =>
      text.isEmpty ? const [] : text.split(' ');

  /// How well the object matches [query] (normalized, see
  /// [normalizeSearch]); lower is better, null is no match:
  ///
  /// 0. the name is the query,
  /// 1. the name starts with the query,
  /// 2. every word of the query is in the name,
  /// 3. every word is in the name or an alias, one in an alias,
  /// 4. every word is in the name, an alias, the category or the pack.
  ///
  /// A query word matches the start of a word; in the name, a word of three
  /// letters or more also matches inside a word ("ofa" finds "sofa").
  int? rank(String query) {
    if (query.isEmpty) return 0;
    if (name == query) return 0;
    if (name.startsWith(query)) return 1;
    final words = query.split(' ');
    bool inName(String word) => nameWords.any(
      (w) => w.startsWith(word) || (word.length >= 3 && w.contains(word)),
    );
    bool starts(List<String> list, String word) =>
        list.any((w) => w.startsWith(word));
    if (words.every(inName)) return 2;
    if (words.every((w) => inName(w) || starts(aliasWords, w))) return 3;
    if (words.every(
      (w) => inName(w) || starts(aliasWords, w) || starts(context, w),
    )) {
      return 4;
    }
    return null;
  }
}

/// The rank of [entry] for [query] (see [ObjectSearchIndex.rank]).
int? objectSearchRank(ObjectEntry entry, String query) =>
    ObjectSearchIndex.of(entry).rank(query);
