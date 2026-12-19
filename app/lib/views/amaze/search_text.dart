/// Search text for the Brush Library and the Objects panel.
library;

final _separators = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

/// [text] in lower case, with punctuation and runs of spaces turned into
/// single spaces, so "  sofa--bed " and "Sofa bed" search the same.
String normalizeSearch(String text) =>
    text.toLowerCase().replaceAll(_separators, ' ').trim();

/// Whether [text] contains [query], which [normalizeSearch] already
/// normalized. An empty query matches everything.
bool searchMatches(String? text, String query) {
  if (query.isEmpty) return true;
  if (text == null) return false;
  return normalizeSearch(text).contains(query);
}
