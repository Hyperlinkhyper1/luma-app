part of '../tool_benchmarks.dart';

/// Everything a run's replay needs, on one clock that only ticks while a
/// model is working: waiting for the model, its thinking, its writing, and
/// ScaleDown's calls. The time luma itself takes to build a file, and the
/// waits between retries, are left out, so two models compare fairly.
class ReplayRecorder {
  ReplayRecorder({int Function()? milliseconds}) : _time = milliseconds ?? _watch();

  static int Function() _watch() {
    final watch = Stopwatch()..start();
    return () => watch.elapsedMilliseconds;
  }

  final int Function() _time;
  int _done = 0;
  int? _since;

  /// `[kind, at, …]`, kind being `r` (thinking, text), `x` (text), `c` (a
  /// call starts, call), `a` (its arguments so far, call, characters), `e`
  /// (it took effect, call) and `t` (a turn starts).
  final List<List<Object>> events = [];
  final List<Map<String, Object?>> calls = [];

  /// A file's state after every change, newest last.
  final Map<String, List<Map<String, Object?>>> versions = {};
  final List<String> _images = [];
  final Map<String, int> _imageAt = {};

  int get now => _done + (_since == null ? 0 : _time() - _since!);

  ({int events, int calls, int at})? _mark;

  void start() {
    _mark = (events: events.length, calls: calls.length, at: _done);
    _since = _time();
  }

  void pause() {
    _done = now;
    _since = null;
  }

  /// Goes on after a [pause] within the same attempt.
  void resume() => _since ??= _time();

  /// Forgets everything since [start]: that attempt failed and is made again.
  void rollback() {
    _first = null;
    final mark = _mark;
    if (mark == null) return;
    events.length = mark.events;
    calls.length = mark.calls;
    _done = mark.at;
    _since = null;
  }

  void turn() => events.add(['t', now]);

  int? _first;

  /// How long the model was really producing tokens, over all its turns: from
  /// each reply's first chunk to its end.
  int generating = 0;

  void firstToken() => _first ??= now;
  void lastToken() {
    if (_first != null) generating += now - _first!;
    _first = null;
  }

  /// Goes on from a recording kept earlier; its clock starts where that one
  /// stopped, so the time in between never shows.
  void restore(Map<String, dynamic> saved) {
    events
      ..clear()
      ..addAll([for (final e in saved['events'] as List) List<Object>.from(e as List)]);
    calls
      ..clear()
      ..addAll([for (final c in saved['calls'] as List) {...c as Map<String, dynamic>}]);
    versions
      ..clear()
      ..addAll({
        for (final e in (saved['versions'] as Map<String, dynamic>).entries)
          e.key: [for (final v in e.value as List) {...v as Map<String, dynamic>}],
      });
    _images
      ..clear()
      ..addAll((saved['images'] as List).cast<String>());
    _imageAt
      ..clear()
      ..addAll({for (final (i, image) in _images.indexed) image: i});
    _done = (saved['done'] as num).toInt();
    generating = (saved['generating'] as num).toInt();
    _since = null;
    _mark = null;
    _first = null;
  }

  void thought(String text) => _say('r', text);
  void wrote(String text) => _say('x', text);

  /// Chunks that arrive within a frame or two of each other are one.
  void _say(String kind, String text) {
    if (text.isEmpty) return;
    final at = now;
    final last = events.lastOrNull;
    if (last != null && last[0] == kind && at - (last[1] as int) < 50) {
      last[2] = '${last[2]}$text';
    } else {
      events.add([kind, at, text]);
    }
  }

  /// [by] is the ScaleDown model making the call, when it isn't the model
  /// under test; a [review] is a look at a file rather than work on one.
  int call({String? name, String? by, bool review = false}) {
    calls.add({
      'name': name ?? '',
      if (by != null) 'by': by,
      if (review) 'review': true,
    });
    events.add(['c', now, calls.length - 1]);
    return calls.length - 1;
  }

  /// Takes the calls from number [from] on out again: they were never carried
  /// out as such.
  void forgetCalls(int from) {
    calls.length = from;
    events.removeWhere((e) => (e[0] == 'c' || e[0] == 'a') && (e[2] as int) >= from);
  }

  void arguments(int call, int characters) {
    final at = now;
    final last = events.lastOrNull;
    calls[call]['endedAt'] = at;
    if (last != null && last[0] == 'a' && last[2] == call && at - (last[1] as int) < 120) {
      last[3] = characters;
    } else {
      events.add(['a', at, call, characters]);
    }
  }

  /// [call] took effect, at the moment its arguments were complete.
  void effect(int call) =>
      events.add(['e', calls[call].remove('endedAt') as int? ?? now, call]);

  int image(String base64) => _imageAt.putIfAbsent(base64, () {
        _images.add(base64);
        return _images.length - 1;
      });

  /// Adds [pages] as [file]'s newest state and says which are new.
  ({int version, List<int> changed}) version(String file, List<({String name, String jpeg})> pages,
      {Map<String, Object?> extra = const {}}) {
    final list = versions.putIfAbsent(file, () => []);
    final before = list.lastOrNull?['pages'] as List? ?? const [];
    final known = {for (final p in before) (p as Map)['i']};
    final now = [
      for (final p in pages) {'n': p.name, 'i': image(p.jpeg)},
    ];
    final changed = [
      for (final (i, p) in now.indexed)
        if (!known.contains(p['i'])) i,
    ];
    list.add({'pages': now, 'changed': changed, ...extra});
    return (version: list.length - 1, changed: changed);
  }

  List<String> get images => _images;

  /// The events in the order they happened: a call's effect is only known
  /// after the whole turn, but belongs where its arguments ended.
  List<List<Object>> get timeline {
    final indexed = [...events.indexed]..sort((a, b) {
        final byTime = (a.$2[1] as int).compareTo(b.$2[1] as int);
        return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
      });
    return [for (final e in indexed) e.$2];
  }
}
