// The reference matches common Latin accents. Keep all other code points
// unchanged, including surrogate pairs and non-Latin combining sequences.
const _groups = {
  'àáâãäåāăą': 'a',
  'çćč': 'c',
  'ďđ': 'd',
  'èéêëēėęě': 'e',
  'ğ': 'g',
  'ìíîïīı': 'i',
  'ł': 'l',
  'ñńň': 'n',
  'òóôõöøōő': 'o',
  'ř': 'r',
  'śšş': 's',
  'ť': 't',
  'ùúûüūůű': 'u',
  'ýÿ': 'y',
  'žźż': 'z',
};
final _letters = <int, String>{
  for (final entry in _groups.entries)
    for (final unit in entry.key.codeUnits) unit: entry.value,
};
final _accent = RegExp('[\u0300-\u036f${_groups.keys.join()}]');
final _separator = RegExp(r'[\s\-_.\/]+');

String foldDropletSearch(String value) {
  final lower = value.toLowerCase();
  if (!_accent.hasMatch(lower)) return lower;
  return lower.replaceAllMapped(
    _accent,
    (m) => _letters[lower.codeUnitAt(m.start)] ?? '',
  );
}

/// One index per mounted panel. Only static layer strings enter the cache.
/// A layer change discards old entries, provider results stay request-local.
class DropletSearchIndex {
  final _normalized = <String, String>{};
  void clear() => _normalized.clear();

  String _fold(String source, bool cache) {
    if (!cache) return foldDropletSearch(source);
    return _normalized[source] ??= foldDropletSearch(source);
  }

  int rank(
    String label,
    List<String> keywords,
    String query, {
    bool cache = true,
  }) {
    if (query.isEmpty) return 1;
    final text = _fold(label, cache);
    if (text.startsWith(query)) return 5;
    var at = text.indexOf(query);
    if (at >= 0) {
      // A phrase crossing separators can only match as a substring.
      if (!_separator.hasMatch(query)) {
        while (at > 0) {
          if (_separator.matchAsPrefix(text, at - 1) != null) return 4;
          at = text.indexOf(query, at + 1);
        }
      }
      return 3;
    }
    for (final keyword in keywords) {
      if (_fold(keyword, cache).contains(query)) return 2;
    }
    return 0;
  }
}
