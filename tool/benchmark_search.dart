// AOT microbenchmark and differential test against db86b66. Measures only
// normalization and ranking. It deliberately excludes rendering and providers.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../pkg/droplets_ui/lib/src/controls/droplet_search_rank.dart';

typedef DropletSearchItem = ({String label, List<String> keywords});

// Common Latin accents without a normalization dependency.
String _foldSearch(String value) {
  const accents = {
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
  var text = value.toLowerCase().replaceAll(RegExp(r'[\u0300-\u036f]'), '');
  for (final entry in accents.entries) {
    text = text.replaceAll(RegExp('[${entry.key}]'), entry.value);
  }
  return text;
}

int _searchRank(DropletSearchItem item, String typed) {
  if (typed.isEmpty) return 1;
  final text = _foldSearch(item.label);
  if (text.startsWith(typed)) return 5;
  if (text.split(RegExp(r'[\s\-_.\/]+')).any((w) => w.startsWith(typed))) {
    return 4;
  }
  if (text.contains(typed)) return 3;
  if (item.keywords.any((w) => _foldSearch(w).contains(typed))) return 2;
  return 0;
}

void main(List<String> args) {
  if (args.length > 1 || (args.isNotEmpty && args.single != '--check')) {
    throw ArgumentError('Expected no arguments or --check');
  }
  const probes = [
    'a',
    'a-',
    'über',
    'ÉCOLE',
    'Ƴ',
    'ó',
    'Şikâyet',
    'ı',
    'I',
    'ł',
    'i\u0307',
    '🙂',
    '漢字',
    'é e',
    '\tB',
    'àbc',
    'b.b',
    'd.',
    '/',
    '  ',
    '\u0301',
    'ñ',
    'n',
    'A_A',
    'bad',
    'g-f',
    'B',
    'zz',
  ];
  final random = Random(17);
  String pick() => probes[random.nextInt(probes.length)];
  final index = DropletSearchIndex();
  for (var i = 0; i < 5000; i++) {
    final item = (label: pick() + pick() + pick(), keywords: [pick(), pick()]);
    final query = pick().trim();
    final typed = _foldSearch(query);
    final expected = _searchRank(item, typed);
    if (foldDropletSearch(query) != typed ||
        foldDropletSearch(item.label) != _foldSearch(item.label) ||
        index.rank(item.label, item.keywords, typed) != expected ||
        index.rank(item.label, item.keywords, typed, cache: false) !=
            expected) {
      throw StateError('Mismatch $i $query $item');
    }
  }

  if (args.isNotEmpty) {
    print('5,000 search ranking and folding cases matched db86b66');
    return;
  }

  final results = <Object>[];
  for (final count in [32, 1000]) {
    final data = List<DropletSearchItem>.generate(
      count,
      (i) => (
        label:
            [
              'Travel notes',
              'Résumé',
              'Friday news',
              'Café meeting',
              'Şikâyet',
              'Design-review',
              'New report',
              'Reading list',
            ][i % 8] +
            ' $i',
        keywords: ['project $i', 'folder ${i % 13}'],
      ),
    );
    const queries = [
      'n',
      'ne',
      'new',
      'new r',
      'ré',
      'note',
      'meet',
      'folder',
      'cafe',
      'sik',
      'zzz',
    ];
    final cache = DropletSearchIndex();
    int workload(bool legacy, bool cold) {
      var sum = 0;
      for (final query in queries) {
        if (cold) cache.clear();
        final typed = legacy ? _foldSearch(query) : foldDropletSearch(query);
        for (final item in data) {
          sum += legacy
              ? _searchRank(item, typed)
              : cache.rank(item.label, item.keywords, typed);
        }
      }
      return sum;
    }

    final expected = workload(true, false);
    final samples = <String, List<int>>{'legacy': [], 'cold': [], 'warm': []};
    for (var round = 0; round < 7; round++) {
      for (final method
          in round.isEven ? samples.keys : samples.keys.toList().reversed) {
        final watch = Stopwatch()..start();
        final checksum = workload(method == 'legacy', method == 'cold');
        watch.stop();
        if (checksum != expected)
          throw StateError('Different ranking checksum');
        samples[method]!.add(watch.elapsedMicroseconds);
      }
    }
    final median = {
      for (final entry in samples.entries)
        entry.key: (entry.value.toList()..sort())[3],
    };
    results.add({
      'items': count,
      'queries': queries,
      'checksum': expected,
      'samplesUs': samples,
      'medianUs': median,
    });
  }
  print(
    const JsonEncoder.withIndent('  ').convert({
      'sdk': Platform.version,
      'host': Platform.operatingSystem,
      'baseline': 'db86b66',
      'differentialCases': 5000,
      'results': results,
    }),
  );
}
