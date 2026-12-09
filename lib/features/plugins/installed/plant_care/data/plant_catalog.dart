import 'dart:convert';

import 'package:flutter/services.dart';

import 'plant_care_models.dart';

final _leadingBarcodeZeros = RegExp(r'^0+');

String? normalizePlantBarcode(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  final normalized = trimmed.replaceFirst(_leadingBarcodeZeros, '');
  return normalized.isEmpty ? '0' : normalized;
}

typedef _PlantName = ({
  PlantSpecies species,
  String text,
  List<String> words,
  bool latin,
});

class PlantCatalog {
  PlantCatalog(
    Iterable<PlantSpecies> species, {
    Map<String, String> barcodes = const {},
  }) : species = List.unmodifiable(species),
       _byId = {for (final entry in species) entry.id: entry},
       _barcodes = {
         for (final entry in barcodes.entries)
           if (normalizePlantBarcode(entry.key) case final String key)
             key: entry.value,
       } {
    if (_byId.length != this.species.length) {
      throw const FormatException('Duplicate plant catalog ID');
    }
    if (_barcodes.values.any((id) => !_byId.containsKey(id))) {
      throw const FormatException('Unknown species in plant barcode catalog');
    }
  }

  factory PlantCatalog.fromJson(Map<String, Object?> json) => PlantCatalog(
    (json['species'] as List<Object?>).cast<Map<String, Object?>>().map(
      PlantSpecies.fromJson,
    ),
    barcodes: (json['barcodes'] as Map<String, Object?>).cast<String, String>(),
  );

  static const assetPath = 'assets/plant_care/catalog.json';

  static Future<PlantCatalog> load() async => PlantCatalog.fromJson(
    jsonDecode(await rootBundle.loadString(assetPath)) as Map<String, Object?>,
  );

  final List<PlantSpecies> species;
  final Map<String, PlantSpecies> _byId;
  final Map<String, String> _barcodes;
  late final List<_PlantName> _names = [
    for (final entry in species) ...[
      _name(entry, entry.latinName, latin: true),
      for (final name in {...entry.commonNames.values, ...entry.aliases})
        _name(entry, name),
    ],
  ];

  PlantSpecies? byId(String id) => _byId[id];

  PlantSpecies? findBarcode(String? value) =>
      _byId[_barcodes[normalizePlantBarcode(value)]];

  List<PlantSpecies> search(String query) {
    final normalized = _normalize(query);
    if (normalized.isEmpty) return species;

    final ranks = <PlantSpecies, int>{};
    for (final name in _names) {
      final rank = switch (name.text) {
        final text when text == normalized => 0,
        final text when text.startsWith(normalized) => 1,
        final text when text.contains(normalized) => 2,
        final text when _fuzzyDistance(text, normalized) != null => 3,
        _ => null,
      };
      if (rank != null && rank < (ranks[name.species] ?? 4)) {
        ranks[name.species] = rank;
      }
    }
    return ranks.keys.toList()..sort((a, b) {
      final rank = ranks[a]!.compareTo(ranks[b]!);
      return rank == 0 ? a.latinName.compareTo(b.latinName) : rank;
    });
  }

  PlantSpecies? matchLabelText(String value) {
    final text = _normalize(value);
    if (text.isEmpty) return null;
    final boundedText = ' $text ';
    final exact = <PlantSpecies, int>{};
    for (final name in _names) {
      if (boundedText.contains(' ${name.text} ') ||
          (_han.hasMatch(name.text) && text.contains(name.text))) {
        final specificity = (name.latin ? 1000 : 0) + name.text.length;
        if (specificity > (exact[name.species] ?? 0)) {
          exact[name.species] = specificity;
        }
      }
    }
    if (exact.isNotEmpty) return _uniqueBest(exact);

    final labelWords = text.split(' ');
    final fuzzy = <PlantSpecies, int>{};
    for (final name in _names) {
      if (name.text.length < 5 || _han.hasMatch(name.text)) continue;
      for (
        var start = 0;
        start + name.words.length <= labelWords.length;
        start++
      ) {
        final candidate = labelWords
            .skip(start)
            .take(name.words.length)
            .join(' ');
        final distance = _fuzzyDistance(name.text, candidate);
        if (distance == null) continue;
        final specificity =
            (3 - distance) * 10000 + (name.latin ? 1000 : 0) + name.text.length;
        if (specificity > (fuzzy[name.species] ?? 0)) {
          fuzzy[name.species] = specificity;
        }
      }
    }
    return _uniqueBest(fuzzy);
  }

  static PlantSpecies? _uniqueBest(Map<PlantSpecies, int> ranks) {
    if (ranks.isEmpty) return null;
    final best = ranks.values.reduce((a, b) => a > b ? a : b);
    final winners = ranks.entries.where((entry) => entry.value == best);
    return winners.length == 1 ? winners.single.key : null;
  }

  static _PlantName _name(
    PlantSpecies species,
    String value, {
    bool latin = false,
  }) {
    final text = _normalize(value);
    return (species: species, text: text, words: text.split(' '), latin: latin);
  }
}

final _word = RegExp(r'[\p{L}\p{M}\p{N}]+', unicode: true);
final _mark = RegExp(r'\p{M}', unicode: true);
final _han = RegExp(r'\p{Script=Han}', unicode: true);

const _latinDiacritics = {
  'àáâãäåāăą': 'a',
  'æ': 'ae',
  'çćč': 'c',
  'èéêëēėęě': 'e',
  'ìíîïī': 'i',
  'ł': 'l',
  'ñń': 'n',
  'òóôõöøō': 'o',
  'œ': 'oe',
  'śš': 's',
  'ß': 'ss',
  'ùúûüū': 'u',
  'ýÿ': 'y',
  'źżž': 'z',
};

final _foldedLatin = {
  for (final entry in _latinDiacritics.entries)
    for (final rune in entry.key.runes) rune: entry.value,
};

String _normalize(String value) {
  final lower = value.toLowerCase();
  final normalized = StringBuffer();
  for (final rune in lower.runes) {
    normalized.write(_foldedLatin[rune] ?? String.fromCharCode(rune));
  }
  return _word
      .allMatches(normalized.toString().replaceAll(_mark, ''))
      .map((match) => match[0]!)
      .join(' ');
}

int? _fuzzyDistance(String name, String candidate) {
  final maxDistance = switch (name.length) {
    < 5 => 0,
    < 10 => 1,
    _ => 2,
  };
  if (maxDistance == 0 ||
      (name.length - candidate.length).abs() > maxDistance) {
    return null;
  }

  var previous = List.generate(candidate.length + 1, (index) => index);
  var beforePrevious = previous;
  for (var row = 1; row <= name.length; row++) {
    final current = List.filled(candidate.length + 1, maxDistance + 1);
    current[0] = row;
    for (var column = 1; column <= candidate.length; column++) {
      final same = name.codeUnitAt(row - 1) == candidate.codeUnitAt(column - 1);
      final deletion = previous[column] + 1;
      final insertion = current[column - 1] + 1;
      final substitution = previous[column - 1] + (same ? 0 : 1);
      var distance = deletion < insertion ? deletion : insertion;
      if (substitution < distance) distance = substitution;
      if (row > 1 &&
          column > 1 &&
          name.codeUnitAt(row - 1) == candidate.codeUnitAt(column - 2) &&
          name.codeUnitAt(row - 2) == candidate.codeUnitAt(column - 1)) {
        final transposition = beforePrevious[column - 2] + 1;
        if (transposition < distance) distance = transposition;
      }
      current[column] = distance;
    }
    beforePrevious = previous;
    previous = current;
  }
  final distance = previous.last;
  return distance <= maxDistance ? distance : null;
}
