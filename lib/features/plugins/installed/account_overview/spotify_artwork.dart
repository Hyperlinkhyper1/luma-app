import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'spotify_models.dart';
import 'spotify_stats.dart';
import 'spotify_store.dart';

/// Finds the pictures for music that came without one.
///
/// Spotify answers cover lookups for a track without an account. Pictures of
/// artists, and covers of tracks from an export without track ids, need the
/// connected account's search.
class SpotifyArtwork extends ChangeNotifier {
  SpotifyArtwork({
    http.Client? client,
    SpotifyStore? store,
    this.findArtist,
    this.findTrack,
  }) : _client = client ?? http.Client(),
       _store = store ?? SpotifyStore();

  static const _fileName = 'spotify_artwork';
  static const _lookups = 4;
  static const _pause = Duration(minutes: 2);
  static final _trackId = RegExp(r'^[A-Za-z0-9]{10,40}$');

  final http.Client _client;
  final SpotifyStore _store;

  /// Search through the connected account. Null means nothing was found, an
  /// exception that it could not look.
  final Future<String?> Function(String name)? findArtist;
  final Future<String?> Function(String name, String artist)? findTrack;

  /// Found pictures by key. An empty address is a lookup that found nothing.
  final _urls = <String, String>{};
  final _failed = <String>{};
  final _queue = Queue<_Lookup>();
  final _queued = <String>{};
  var _running = 0;
  var _unsaved = false;
  DateTime? _resumeAt;
  bool _disposed = false;

  /// Whether the account search can be used at all.
  bool searchable = false;

  Future<void>? _loadTask;
  Future<void> load() => _loadTask ??= _load();

  Future<void> _load() async {
    try {
      final bytes = await _store.read(_fileName);
      if (bytes == null || _disposed) return;
      final saved = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      for (final MapEntry(:key, :value) in saved.entries) {
        if (value is String) _urls.putIfAbsent(key, () => value);
      }
      notifyListeners();
    } catch (_) {
      // Covers are looked up again.
    }
  }

  static String? _trackKey(SpotifyItem item) {
    final id = item.trackId;
    return id != null && _trackId.hasMatch(id) ? 'track:$id' : null;
  }

  static String _artistKey(SpotifyItem item) =>
      'artist:${item.name.toLowerCase()}';

  static String _searchKey(SpotifyItem item) =>
      'search:${item.subtitle.toLowerCase()}|${item.name.toLowerCase()}';

  String? _found(String? key) {
    final url = key == null ? null : _urls[key];
    return url == null || url.isEmpty ? null : url;
  }

  /// The picture for [item], if it is known by now.
  String? urlFor(SpotifyItem item, SpotifyKind kind) =>
      item.imageUrl ??
      (kind == SpotifyKind.artist ? _found(_artistKey(item)) : null) ??
      _found(_trackKey(item)) ??
      (kind == SpotifyKind.track ? _found(_searchKey(item)) : null);

  /// Starts looking for [item]'s picture. Safe to call on every build.
  void request(SpotifyItem item, SpotifyKind kind) {
    if (item.imageUrl != null) return;
    final trackKey = _trackKey(item);
    if (kind == SpotifyKind.artist && searchable && findArtist != null) {
      final key = _artistKey(item);
      if (_canLookUp(key)) {
        _add(_Lookup(key, () => findArtist!(item.name)));
        return;
      }
      if (_queued.contains(key)) return;
      if (_found(key) != null) return;
    }
    if (trackKey != null) {
      if (_canLookUp(trackKey)) {
        _add(_Lookup(trackKey, () => _cover(item.trackId!)));
      }
    } else if (kind == SpotifyKind.track && searchable && findTrack != null) {
      final key = _searchKey(item);
      if (_canLookUp(key)) {
        _add(_Lookup(key, () => findTrack!(item.name, item.subtitle)));
      }
    }
  }

  bool _canLookUp(String key) =>
      !_disposed &&
      !_urls.containsKey(key) &&
      !_failed.contains(key) &&
      !_queued.contains(key);

  void _add(_Lookup lookup) {
    final resumeAt = _resumeAt;
    if (resumeAt != null && DateTime.now().isBefore(resumeAt)) return;
    _queued.add(lookup.key);
    _queue.add(lookup);
    _next();
  }

  void _next() {
    while (_running < _lookups && _queue.isNotEmpty) {
      _running++;
      unawaited(_run(_queue.removeFirst()));
    }
    if (_running == 0 && _unsaved) unawaited(_save());
  }

  Future<void> _run(_Lookup lookup) async {
    try {
      // Never inside the build that asked.
      await Future<void>.value();
      final url = await lookup.find();
      if (_disposed) return;
      _urls[lookup.key] = url ?? '';
      _unsaved = true;
    } on _TooManyRequests {
      _resumeAt = DateTime.now().add(_pause);
      _queue.clear();
      _queued.clear();
    } catch (_) {
      _failed.add(lookup.key);
    } finally {
      _running--;
      _queued.remove(lookup.key);
      if (!_disposed) {
        notifyListeners();
        _next();
      }
    }
  }

  Future<String?> _cover(String trackId) async {
    final response = await _client
        .get(
          Uri.https('open.spotify.com', '/oembed', {
            'url': 'spotify:track:$trackId',
          }),
        )
        .timeout(const Duration(seconds: 20));
    switch (response.statusCode) {
      case 200:
        final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
        final url = Uri.tryParse(body['thumbnail_url'] as String? ?? '');
        final trusted =
            url != null &&
            url.scheme == 'https' &&
            (url.host.endsWith('.spotifycdn.com') ||
                url.host.endsWith('.scdn.co'));
        return trusted ? '$url' : null;
      case 404:
        return null;
      case 429:
        throw const _TooManyRequests();
      default:
        throw http.ClientException('HTTP ${response.statusCode}');
    }
  }

  Future<void> _save() async {
    _unsaved = false;
    try {
      await load();
      await _store.write(
        _fileName,
        Uint8List.fromList(utf8.encode(jsonEncode(_urls))),
      );
    } catch (_) {
      // Covers are looked up again next time.
    }
  }

  /// Forgets every picture, which is also a list of what was listened to.
  Future<void> clear() async {
    _queue.clear();
    _queued.clear();
    _urls.clear();
    _failed.clear();
    _unsaved = false;
    if (!_disposed) notifyListeners();
    try {
      await _store.delete(_fileName);
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    _queue.clear();
    _client.close();
    super.dispose();
  }
}

class _Lookup {
  const _Lookup(this.key, this.find);

  final String key;
  final Future<String?> Function() find;
}

class _TooManyRequests implements Exception {
  const _TooManyRequests();
}
