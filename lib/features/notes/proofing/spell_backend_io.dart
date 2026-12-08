import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:win32/win32.dart';

import 'note_spelling.dart';

SpellBackend createPlatformSpellBackend() {
  // Widget tests run on developer machines with whatever dictionaries are
  // installed there; they pass their own backend instead.
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return const NoSpellBackend();
  }
  if (Platform.isWindows) return WindowsSpellBackend();
  if (Platform.isAndroid || Platform.isIOS) return SystemSpellBackend();
  return const NoSpellBackend();
}

/// Windows' own spell checker (the one Word and Edge use), through its COM
/// spelling API. It reads the dictionaries of the languages installed in
/// Windows Settings and works offline.
class WindowsSpellBackend implements SpellBackend {
  SpellCheckerFactory? _factory;
  bool _failed = false;
  final Map<String, ISpellChecker?> _checkers = {};

  /// Suggestions already looked up, by language and word. Each lookup is a
  /// slow blocking call, so a word is only ever asked about once.
  final Map<String, List<String>> _suggestions = {};
  static const _suggestionLimit = 2000;

  static const _regions = {
    'en': ['en-US', 'en-GB', 'en-AU', 'en-CA', 'en-IN'],
    'nl': ['nl-NL', 'nl-BE'],
    'fr': ['fr-FR', 'fr-BE', 'fr-CA', 'fr-CH'],
    'es': ['es-ES', 'es-MX', 'es-US'],
    'de': ['de-DE', 'de-AT', 'de-CH'],
  };

  SpellCheckerFactory? get _spellFactory {
    if (_factory != null || _failed) return _factory;
    try {
      final hr = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
      if (FAILED(hr) && hr != RPC_E_CHANGED_MODE) {
        _failed = true;
        return null;
      }
      _factory = SpellCheckerFactory.createInstance();
    } catch (_) {
      _failed = true;
    }
    return _factory;
  }

  /// Language tags to try for [language], the one matching Windows' own
  /// region first ("en" on a Dutch machine → en-NL if installed, else en-US).
  static List<String> _tagsFor(String language) {
    final system = Platform.localeName.replaceAll('_', '-').split('.').first;
    return {
      if (system.toLowerCase().startsWith('$language-')) system,
      ...?_regions[language],
      language,
    }.toList();
  }

  ISpellChecker? _checker(String language) {
    if (_checkers.containsKey(language)) return _checkers[language];
    ISpellChecker? found;
    final factory = _spellFactory;
    if (factory != null) {
      for (final tag in _tagsFor(language)) {
        final pTag = tag.toNativeUtf16();
        final pSupported = calloc<Int32>();
        try {
          if (factory.isSupported(pTag, pSupported) != S_OK ||
              pSupported.value == 0) {
            continue;
          }
          final out = calloc<COMObject>();
          if (factory.createSpellChecker(pTag, out.cast()) == S_OK &&
              !out.ref.isNull) {
            found = ISpellChecker(out);
            break;
          }
          free(out);
        } catch (_) {
          continue;
        } finally {
          free(pTag);
          free(pSupported);
        }
      }
    }
    return _checkers[language] = found;
  }

  @override
  Future<bool> supports(String language) async => _checker(language) != null;

  @override
  Future<List<SpellHit>?> check(String text, String language) async {
    final checker = _checker(language);
    if (checker == null) return null;
    final hits = <SpellHit>[];
    final pText = text.toNativeUtf16();
    try {
      final out = calloc<COMObject>();
      if (FAILED(checker.check(pText, out.cast())) || out.ref.isNull) {
        free(out);
        return hits;
      }
      final errors = IEnumSpellingError(out);
      while (true) {
        final pError = calloc<COMObject>();
        if (errors.next(pError.cast()) != S_OK || pError.ref.isNull) {
          free(pError);
          break;
        }
        final error = ISpellingError(pError);
        final start = error.startIndex;
        final length = error.length;
        if (start + length > text.length) continue;
        final action = error.correctiveAction;
        final List<String>? suggestions;
        if (action == CORRECTIVE_ACTION_REPLACE) {
          final replacement = error.replacement;
          suggestions = [replacement.toDartString()];
          CoTaskMemFree(replacement.cast());
        } else if (action == CORRECTIVE_ACTION_GET_SUGGESTIONS) {
          suggestions =
              _suggestions['$language\u0000${text.substring(start, start + length)}'];
        } else {
          suggestions = const [];
        }
        hits.add((
          start: start,
          length: length,
          suggestions: suggestions,
          repeated: action == CORRECTIVE_ACTION_DELETE,
        ));
      }
    } finally {
      free(pText);
    }
    return hits;
  }

  @override
  Future<List<String>> suggest(String word, String language) async {
    final key = '$language\u0000$word';
    final known = _suggestions[key];
    if (known != null) return known;
    final checker = _checker(language);
    if (checker == null) return const [];
    final found = _suggest(checker, word);
    if (_suggestions.length >= _suggestionLimit) _suggestions.clear();
    return _suggestions[key] = found;
  }

  static List<String> _suggest(ISpellChecker checker, String word) {
    final found = <String>[];
    final pWord = word.toNativeUtf16();
    final out = calloc<COMObject>();
    try {
      if (FAILED(checker.suggest(pWord, out.cast())) || out.ref.isNull) {
        free(out);
        return found;
      }
      final strings = IEnumString(out);
      final pString = calloc<Pointer<Utf16>>();
      final pFetched = calloc<Uint32>();
      try {
        while (found.length < 5 &&
            strings.next(1, pString, pFetched) == S_OK &&
            pFetched.value == 1) {
          found.add(pString.value.toDartString());
          CoTaskMemFree(pString.value.cast());
        }
      } finally {
        free(pString);
        free(pFetched);
      }
    } finally {
      free(pWord);
    }
    return found;
  }

  @override
  void dispose() {
    _checkers.clear();
    _suggestions.clear();
    _factory = null;
  }
}

/// The Android / iOS system spell checker, the one the keyboard uses.
class SystemSpellBackend implements SpellBackend {
  @override
  Future<bool> supports(String language) async =>
      (await check('a', language)) != null;

  @override
  Future<List<SpellHit>?> check(String text, String language) async {
    try {
      // A fresh service per call: one instance merges each answer with the
      // last, which only makes sense for a single text field.
      final spans = await DefaultSpellCheckService().fetchSpellCheckSuggestions(
        Locale(language),
        text,
      );
      if (spans == null) return null;
      return [
        for (final span in spans)
          (
            start: span.range.start,
            length: span.range.end - span.range.start,
            suggestions: span.suggestions.take(5).toList(),
            repeated: false,
          ),
      ];
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<List<String>> suggest(String word, String language) async {
    final hits = await check(word, language);
    if (hits == null || hits.isEmpty) return const [];
    return hits.first.suggestions ?? const [];
  }

  @override
  void dispose() {}
}
