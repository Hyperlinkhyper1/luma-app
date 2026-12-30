import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/plugins/installed/account_overview/spotify_api.dart';
import 'package:luma/features/plugins/installed/account_overview/spotify_artwork.dart';
import 'package:luma/features/plugins/installed/account_overview/spotify_history.dart';
import 'package:luma/features/plugins/installed/account_overview/spotify_models.dart';
import 'package:luma/features/plugins/installed/account_overview/spotify_repository.dart';
import 'package:luma/features/plugins/installed/account_overview/spotify_scope.dart';
import 'package:luma/features/plugins/installed/account_overview/spotify_stats.dart';
import 'package:luma/features/plugins/installed/account_overview/spotify_store.dart';
import 'package:luma/features/plugins/installed/account_overview/ui/spotify_tab.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/security/secure_secret_store.dart';
import 'package:luma/theme/luma_theme.dart';

void main() {
  group('page', () {
    testWidgets('shows minutes and changes period without signing in', (
      tester,
    ) async {
      final repository = _repository();
      await repository.load();
      repository.seedHistoryForTest(SpotifyHistory.parse(_export(), zip: true));
      await _pump(tester, repository);

      expect(find.text('4 min'), findsWidgets);
      expect(find.text('Add import'), findsOneWidget);
      expect(find.text('Replace import'), findsOneWidget);
      expect(find.text('Connect Spotify'), findsOneWidget);
      expect(find.text('Top artists'), findsOneWidget);
      expect(find.text('3 min'), findsWidgets);
      expect(find.text('1 play'), findsWidgets);
      expect(find.text('1 min'), findsWidgets);
      expect(find.text('3 plays'), findsWidgets);
      expect(find.text('3 min · 1 play'), findsOneWidget);
      expect(find.text('1 min · 3 plays'), findsOneWidget);
      expect(find.text('Album B'), findsWidgets);
      expect(find.text('2026'), findsOneWidget);
      expect(find.text('2025'), findsOneWidget);

      await tester.tap(find.text('2025'));
      await tester.pumpAndSettle();
      expect(find.text('Album B'), findsNothing);
      expect(find.text('<1 min'), findsWidgets);

      await tester.tap(find.text('Remove import'));
      await tester.pumpAndSettle();
      expect(find.text('Import Spotify history'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('puts the import and the connected account on one page', (
      tester,
    ) async {
      final repository = _repository()
        ..seedForTest(_snapshot())
        ..seedHistoryForTest(SpotifyHistory.parse(_export(), zip: true));
      await _pump(tester, repository);

      expect(find.text('Listener'), findsOneWidget);
      expect(find.text('Saved tracks'), findsOneWidget);
      expect(find.text('Playlists'), findsOneWidget);
      expect(find.text('Top albums'), findsOneWidget);
      // The history outranks Spotify's own list.
      expect(find.text('Artist B'), findsWidgets);
      expect(find.text('Live Artist'), findsNothing);

      await tester.tap(find.text('Long').last);
      await tester.pumpAndSettle();
      expect(find.text('Open in Spotify'), findsOneWidget);
      expect(find.text('First played'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('fits a phone', (tester) async {
      tester.view.physicalSize = const Size(390, 5000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repository = _repository()
        ..seedForTest(_snapshot())
        ..seedHistoryForTest(SpotifyHistory.parse(_export(), zip: true));
      await _pump(tester, repository);
      expect(find.text('Highlights'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('still shows an import saved by an older version', (
      tester,
    ) async {
      final summary = {
        'ms': 120000,
        'plays': 3,
        'artists': [
          ['Old Artist', ''],
        ],
        'tracks': [
          ['Old Track', 'Old Artist'],
        ],
      };
      final repository = _repository({
        'account_overview.spotify.local_history': jsonEncode({
          'first': '2025-01-01T00:00:00.000Z',
          'last': '2026-01-01T00:00:00.000Z',
          'all': summary,
          'sixMonths': summary,
          'fourWeeks': summary,
          'recent': <Object>[],
        }),
      });
      await repository.load();
      expect(repository.historyIsOutdated, isTrue);
      await _pump(tester, repository);
      expect(find.text('Old Track'), findsOneWidget);
      expect(find.text('2 min'), findsOneWidget);
      expect(find.textContaining('older version'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('history', () {
    final history = SpotifyHistory.parse(_export(), zip: true);

    test('combines audio parts and ranks music by listening time', () {
      expect(history.first, DateTime.utc(2025, 1, 1));
      expect(history.last, DateTime.utc(2026, 12, 1));
      final all = history.stats(SpotifyPeriod.all);
      expect(all.plays, 4);
      expect(all.milliseconds, 270000);
      expect(all.tracks.map((item) => item.name), ['Long', 'Short']);
      expect(all.tracks.map((item) => item.milliseconds), [210000, 60000]);
      expect(all.albums.map((item) => item.name), ['Album B', 'Album A']);
      expect(all.artists.first.trackId, _longId);
      expect(history.stats(SpotifyPeriod.sixMonths).plays, 3);
      final recent = history.stats(SpotifyPeriod.fourWeeks);
      expect(recent.plays, 2);
      expect(recent.artists.map((item) => item.name), ['Artist B', 'Artist A']);
      expect(recent.newArtists, 1);
      expect(history.recent(2).first.name, 'Short');
    });

    test('can rank by plays, one year at a time', () {
      final all = history.stats(SpotifyPeriod.all, sort: SpotifySort.plays);
      expect(all.tracks.map((item) => item.name), ['Short', 'Long']);
      expect(all.tracks.first.plays, 3);
      expect(history.years, [2026, 2025]);

      final year = history.stats('2026');
      expect(year.plays, 3);
      expect(year.timeline, hasLength(12));
      expect(year.timeline[10].plays, greaterThan(0));
      // The export starts on 1 January 2025 in UTC, which is only a whole
      // year to compare with where that is also the local date.
      final previous = year.previousMilliseconds;
      expect(previous, anyOf(isNull, 15000));
    });

    test('adds up hours, days, streaks and sessions', () {
      final bytes = _jsonBytes([
        for (final (at, ms) in [
          ('2026-03-01T12:00:00Z', 600000),
          ('2026-03-01T12:10:00Z', 600000),
          ('2026-03-02T12:00:00Z', 300000),
          ('2026-03-05T12:00:00Z', 300000),
        ])
          {..._play('2026-03-01', 'Artist', 'Song', ms), 'ts': at},
      ]);
      final stats = SpotifyHistory.parse(
        bytes,
        zip: false,
      ).stats(SpotifyPeriod.all);
      expect(stats.activeDays, 3);
      expect(stats.totalDays, 5);
      expect(stats.timeline.map((bucket) => bucket.plays), [2, 1, 0, 0, 1]);
      expect(stats.longestStreak!.value, 2);
      expect(stats.biggestDay!.start, DateTime(2026, 3, 1));
      expect(stats.longestSession!.value, 1200000);
      expect(stats.onRepeat!.plays, 2);
      final hour = DateTime.utc(2026, 3, 1, 12).toLocal().hour;
      expect(stats.hours[hour].plays, 4);
      expect(stats.weekdays.map((bucket) => bucket.plays), [
        1, 0, 0, 1, 0, 0, 2, //
      ]);
    });

    test('compares with the period before', () {
      final stats = SpotifyHistory.parse(
        _jsonBytes([
          _play('2025-01-01', 'Gone', 'Gone', 60000),
          _play('2026-03-01', 'Same', 'Same', 60000),
          _play('2026-04-10', 'Fresh', 'Fresh', 90000),
          _play('2026-04-09', 'Same', 'Same', 60000),
        ]),
        zip: false,
      ).stats(SpotifyPeriod.fourWeeks);
      expect(stats.previousMilliseconds, 60000);
      expect(stats.artists.map((item) => item.previousRank), [null, 1]);
      expect(
        history.stats(SpotifyPeriod.all).comparable,
        isFalse,
        reason: 'nothing came before everything',
      );
    });

    test('counts a play that Spotify listed twice once', () {
      final play = _play('2026-01-01', 'Artist', 'Song', 60000);
      final stats = SpotifyHistory.parse(
        _jsonBytes([play, play]),
        zip: false,
      ).stats(SpotifyPeriod.all);
      expect(stats.plays, 1);
    });

    test('measures skips only where the export recorded them', () {
      expect(history.stats(SpotifyPeriod.all).skipRate, isNull);
      final stats = SpotifyHistory.parse(
        _jsonBytes([
          {
            ..._play('2026-01-01', 'A', 'One', 1000),
            'skipped': true,
            'shuffle': true,
          },
          {..._play('2026-01-02', 'A', 'Two', 1000), 'skipped': false},
          _play('2026-01-03', 'A', 'Three', 1000),
        ]),
        zip: false,
      ).stats(SpotifyPeriod.all);
      expect(stats.skipRate, 0.5);
      expect(stats.shuffleRate, 0.5);
    });

    test('tells the story of one artist, track or album', () {
      final artist = history.detail(
        SpotifyKind.artist,
        const SpotifyItem(name: 'Artist A', subtitle: ''),
      )!;
      expect(artist.plays, 3);
      expect(artist.milliseconds, 60000);
      expect(artist.first, DateTime.utc(2025, 1, 1));
      expect(artist.tracks.single.name, 'Short');
      final album = history.detail(
        SpotifyKind.album,
        const SpotifyItem(name: 'Album B', subtitle: 'Artist B'),
      )!;
      expect(album.plays, 1);
      expect(
        history.detail(
          SpotifyKind.track,
          const SpotifyItem(name: 'Short', subtitle: 'Artist B'),
        ),
        isNull,
      );
    });

    test('remembers this day in earlier years', () {
      final memories = SpotifyHistory.parse(
        _jsonBytes([
          {
            ..._play('2024-06-01', 'A', 'Back then', 60000),
            'ts': '2024-06-01T12:00:00Z',
          },
          _play('2026-01-01', 'A', 'Now', 60000),
        ]),
        zip: false,
      ).onThisDay(DateTime(2026, 6, 1));
      expect(memories.single.year, 2024);
      expect(memories.single.track.name, 'Back then');
    });

    test('carries on with plays from the connected account', () {
      SpotifyPlay play(String at, {int ms = 180000}) => SpotifyPlay(
        item: const SpotifyItem(
          name: 'Live',
          subtitle: 'Artist A, Guest',
          trackId: _shortId,
        ),
        artist: 'Artist A',
        album: 'Album A',
        playedAt: DateTime.parse(at),
        durationMs: ms,
      );

      expect(
        history.withLive([
          play('2026-11-30T00:00:00Z'),
          play('2026-12-01T00:00:30Z'),
        ]),
        same(history),
        reason: 'both are in the export already',
      );
      final live = history.withLive([play('2026-12-03T10:00:00Z')]);
      expect(live.length, 5);
      expect(live.hasLivePlays, isTrue);
      expect(live.lastImported, history.last);
      expect(live.recent(1).single.name, 'Live');
      expect(
        live.withLive([play('2026-12-03T10:00:00Z')]),
        same(live),
        reason: 'a second refresh reports the same plays',
      );

      expect(history.withLiveFrom(live).length, 5);
      final newer = SpotifyHistory.parse(
        _jsonBytes([
          _play('2026-12-04', 'Artist A', 'Live', 90000),
          _play('2026-12-01', 'Artist A', 'Short', 30000),
        ]),
        zip: false,
      );
      expect(
        newer.withLiveFrom(live),
        same(newer),
        reason: 'the newer export covers the live play',
      );
    });

    test('survives being saved', () {
      final reopened = SpotifyHistory.decode(history.encode());
      final stats = reopened.stats(SpotifyPeriod.all);
      expect(stats.milliseconds, 270000);
      expect(stats.albums.first.name, 'Album B');
      expect(stats.tracks.first.trackId, _longId);
      expect(reopened.last, history.last);
    });

    test('reads a Spotify account-data music JSON file', () {
      final bytes = _jsonBytes([
        {
          'endTime': '2026-03-31 13:15',
          'artistName': 'Artist',
          'trackName': 'Track',
          'msPlayed': 60001,
        },
      ]);
      final history = SpotifyHistory.parse(bytes, zip: false);
      expect(history.last, DateTime.utc(2026, 3, 31, 13, 15));
      final stats = history.stats(SpotifyPeriod.all);
      expect(stats.minutes, 1);
      expect(stats.albums, isEmpty);
      expect(stats.tracks.single.trackId, isNull);
    });

    test('parses multiple files and merges imports without duplicates', () {
      final first = SpotifyHistory.parse(
        _jsonBytes([
          {
            'endTime': '2025-01-01 00:00',
            'artistName': 'Artist A',
            'trackName': 'Short',
            'msPlayed': 15000,
          },
          _play('2025-06-01', 'Artist C', 'Only First', 120000),
        ]),
        zip: false,
      );
      final second = SpotifyHistory.parseFiles([
        (bytes: _export(), zip: true),
        (
          bytes: _jsonBytes([
            _play('2026-12-10', 'Artist D', 'Extra', 180000),
          ]),
          zip: false,
        ),
      ]);
      final withLive = first.withLive([
        SpotifyPlay(
          item: const SpotifyItem(
            name: 'Covered Live',
            subtitle: 'Artist A',
            trackId: _shortId,
          ),
          artist: 'Artist A',
          album: 'Album A',
          playedAt: DateTime.utc(2026, 12, 5),
          durationMs: 60000,
        ),
        SpotifyPlay(
          item: const SpotifyItem(
            name: 'Newest Live',
            subtitle: 'Artist A',
            trackId: _shortId,
          ),
          artist: 'Artist A',
          album: 'Album A',
          playedAt: DateTime.utc(2026, 12, 15),
          durationMs: 60000,
        ),
      ]);

      final merged = withLive.merge(second);
      // 1 unique from first + 4 from _export() (1 overlaps first) + 1 Extra + 1 Newest Live.
      expect(merged.length, 7);
      expect(merged.hasLivePlays, isTrue);
      expect(merged.lastImported, DateTime.utc(2026, 12, 10));
      final stats = merged.stats(SpotifyPeriod.all);
      expect(stats.plays, 7);
      final shortTrack = stats.tracks.firstWhere((t) => t.name == 'Short');
      expect(shortTrack.trackId, _shortId);
      expect(stats.tracks.any((t) => t.name == 'Only First'), isTrue);
      expect(stats.tracks.any((t) => t.name == 'Extra'), isTrue);
      expect(stats.tracks.any((t) => t.name == 'Newest Live'), isTrue);
      expect(stats.tracks.any((t) => t.name == 'Covered Live'), isFalse);
    });
  });

  group('storage', () {
    test(
      'persists and removes history without a connection or HTTP requests',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        FlutterSecureStorage.setMockInitialValues({});
        final directory = await Directory.systemTemp.createTemp(
          'luma-spotify-history-',
        );
        addTearDown(() => directory.delete(recursive: true));
        final secrets = SecureSecretStore(storageDir: directory);
        var networkRequests = 0;
        SpotifyRepository repository() {
          final client = MockClient((_) async {
            networkRequests++;
            throw StateError('Unexpected Spotify request');
          });
          final store = SpotifyStore(secrets: secrets, directory: directory);
          final repository = SpotifyRepository(
            secrets: secrets,
            store: store,
            artwork: SpotifyArtwork(client: client, store: store),
            api: SpotifyApi(client: client),
          );
          addTearDown(repository.dispose);
          return repository;
        }

        final first = repository();
        await first.importHistory(_export(), zip: true);
        expect(first.connected, isFalse);
        expect(await first.exportConnection(), isNull);
        await first.importHistory(_export(), zip: true);
        expect(first.history?.length, 4);
        await first.importHistory(
          _jsonBytes([_play('2026-12-10', 'Artist D', 'Added', 120000)]),
          zip: false,
          replace: false,
        );
        expect(first.history?.length, 5);
        await expectLater(
          first.importHistory(_jsonBytes([]), zip: false),
          throwsFormatException,
        );
        expect(first.history?.length, 5);

        final saved = File('${directory.path}/spotify_history.dat');
        expect(await saved.exists(), isTrue);
        expect(
          latin1.decode(await saved.readAsBytes()).contains('Artist'),
          isFalse,
        );

        final reopened = repository();
        await reopened.load();
        expect(
          reopened.statsFor(SpotifyPeriod.all, SpotifySort.time)?.milliseconds,
          390000,
        );
        await reopened.clearHistory();
        expect(await saved.exists(), isFalse);

        final cleared = repository();
        await cleared.load();
        expect(cleared.hasHistory, isFalse);
        expect(networkRequests, 0);
      },
    );
  });

  group('covers', () {
    late List<Uri> requests;
    late SpotifyArtwork artwork;
    var status = 200;
    var thumbnail = 'https://image-cdn-fa.spotifycdn.com/image/cover';

    setUp(() {
      requests = [];
      status = 200;
      thumbnail = 'https://image-cdn-fa.spotifycdn.com/image/cover';
      artwork = SpotifyArtwork(
        store: _NoStore(),
        client: MockClient((request) async {
          requests.add(request.url);
          return http.Response(
            jsonEncode({'thumbnail_url': thumbnail}),
            status,
          );
        }),
        findArtist: (name) async =>
            name == 'Known' ? 'https://i.scdn.co/image/known' : null,
      );
    });
    tearDown(() => artwork.dispose());

    Future<String?> cover(SpotifyItem item, SpotifyKind kind) async {
      for (var i = 0; i < 3; i++) {
        artwork.request(item, kind);
        await pumpEventQueue();
      }
      return artwork.urlFor(item, kind);
    }

    const song = SpotifyItem(
      name: 'Short',
      subtitle: 'Artist A',
      trackId: _shortId,
    );

    test('come from the track, once', () async {
      expect(await cover(song, SpotifyKind.track), thumbnail);
      expect(await cover(song, SpotifyKind.album), thumbnail);
      expect(requests.single.host, 'open.spotify.com');
      expect(requests.single.queryParameters, {
        'url': 'spotify:track:$_shortId',
      });
    });

    test('of an artist come from the account, or else a track', () async {
      const known = SpotifyItem(name: 'Known', subtitle: '', trackId: _shortId);
      const unknown = SpotifyItem(
        name: 'Unknown',
        subtitle: '',
        trackId: _shortId,
      );
      artwork.searchable = true;
      expect(
        await cover(known, SpotifyKind.artist),
        'https://i.scdn.co/image/known',
      );
      expect(requests, isEmpty);
      expect(await cover(unknown, SpotifyKind.artist), thumbnail);
    });

    test('are only taken from Spotify', () async {
      thumbnail = 'https://example.com/cover.png';
      expect(await cover(song, SpotifyKind.track), isNull);
      expect(requests, hasLength(1));
    });

    test('wait when Spotify asks for a pause', () async {
      status = 429;
      expect(await cover(song, SpotifyKind.track), isNull);
      expect(requests, hasLength(1));
    });
  });
}

const _shortId = '4cOdK2wGLETKBW3PvgPWqT';
const _longId = '0gxyHStUsqpMadRV0Di1Qt';

SpotifyRepository _repository([Map<String, String> secrets = const {}]) {
  final store = _NoStore();
  final client = MockClient((_) async => http.Response('', 404));
  final repository = SpotifyRepository(
    secrets: _MemorySecretStore({...secrets}),
    store: store,
    artwork: SpotifyArtwork(client: client, store: store),
    api: SpotifyApi(client: client),
  );
  addTearDown(repository.dispose);
  return repository;
}

Future<void> _pump(WidgetTester tester, SpotifyRepository repository) async {
  if (tester.view.physicalSize.width > 400) {
    tester.view.physicalSize = const Size(1600, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }
  await tester.pumpWidget(
    MaterialApp(
      theme: LumaTheme.dark,
      localizationsDelegates: L.localizationsDelegates,
      supportedLocales: L.supportedLocales,
      locale: const Locale('en'),
      home: SpotifyScope(
        repository: repository,
        child: const Scaffold(body: SpotifyTab()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

SpotifySnapshot _snapshot() => SpotifySnapshot(
  displayName: 'Listener',
  profileUrl: null,
  followers: 3,
  topArtists: const [SpotifyItem(name: 'Live Artist', subtitle: '')],
  topTracks: const [],
  recentTracks: const [],
  savedTracks: 42,
  playlists: 7,
  fetchedAt: DateTime.now(),
  timeRange: 'medium_term',
);

Uint8List _export() {
  final archive = Archive();
  void add(String name, List<Object> rows) {
    final bytes = _jsonBytes(rows);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  add('Spotify Extended Streaming History/Streaming_History_Audio_2025.json', [
    _play('2025-01-01', 'Artist A', 'Short', 15000),
  ]);
  add('Spotify Extended Streaming History/Streaming_History_Audio_2026.json', [
    _play('2026-09-01', 'Artist A', 'Short', 15000),
    _play('2026-11-25', 'Artist B', 'Long', 210000, id: _longId),
    {
      'ts': '2026-11-26T00:00:00Z',
      'ms_played': 120000,
      'episode_name': 'Podcast',
    },
  ]);
  add(
    'Spotify Extended Streaming History/Streaming_History_Audio_2026_1.json',
    [
      _play('2026-12-01', 'Artist A', 'Short', 30000),
      _play('2026-12-02', 'Artist A', 'Skipped', 0),
    ],
  );
  add('Spotify Extended Streaming History/Streaming_History_Video_2026.json', [
    _play('2026-12-03', 'Artist C', 'Video', 300000),
  ]);
  return ZipEncoder().encodeBytes(archive);
}

Map<String, dynamic> _play(
  String date,
  String artist,
  String track,
  int ms, {
  String id = _shortId,
}) => {
  'ts': '${date}T00:00:00Z',
  'ms_played': ms,
  'master_metadata_album_artist_name': artist,
  'master_metadata_album_album_name': 'Album ${artist.split(' ').last}',
  'master_metadata_track_name': track,
  'spotify_track_uri': 'spotify:track:$id',
  'ip_addr': '192.0.2.1',
};

Uint8List _jsonBytes(Object data) =>
    Uint8List.fromList(utf8.encode(jsonEncode(data)));

class _NoStore extends SpotifyStore {
  @override
  Future<Uint8List?> read(String name) async => null;

  @override
  Future<void> write(String name, Uint8List data) async {}

  @override
  Future<void> delete(String name) async {}
}

class _MemorySecretStore extends SecureSecretStore {
  _MemorySecretStore(this.values);

  final Map<String, String> values;

  @override
  Future<String?> read(String name) async => values[name];

  @override
  Future<void> delete(String name) async {
    values.remove(name);
  }
}
