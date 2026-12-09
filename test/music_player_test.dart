import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/music_player/music_mini_player.dart';
import 'package:luma/features/plugins/installed/music_player/music_playback_backend.dart';
import 'package:luma/features/plugins/installed/music_player/music_player_page.dart';
import 'package:luma/features/plugins/installed/music_player/music_player_repository.dart';
import 'package:luma/features/plugins/installed/music_player/music_player_scope.dart';
import 'package:luma/features/plugins/installed/music_player/music_source.dart';
import 'package:luma/features/plugins/installed/music_player/music_store.dart';
import 'package:luma/features/plugins/installed/music_player/music_tag_reader.dart';
import 'package:luma/features/plugins/installed/music_player/music_track.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';
import 'package:luma/theme/theme_style.dart';

class FakeSource extends MusicSource {
  FakeSource(this.entries);

  List<MusicFileEntry> entries;
  MusicAccess accessResult = MusicAccess.granted;
  final List<String> roots = [];

  @override
  Future<MusicAccess> requestAccess() async => accessResult;

  @override
  Future<List<MusicFileEntry>> load({MusicScanProgress? onProgress}) async {
    onProgress?.call(entries.length, entries.length);
    return entries;
  }

  @override
  bool get supportsCustomFolders => true;

  @override
  List<String> get customRoots => roots;

  @override
  Future<void> addRoot(String path) async => roots.add(path);

  @override
  Future<void> removeRoot(String path) async => roots.remove(path);

  @override
  void restoreRoots(List<String> paths) => roots.addAll(paths);
}

class FakeTagReader {
  int calls = 0;
  final Map<String, MusicTags> byPath = {};

  MusicTags call(File file) {
    calls++;
    return byPath[file.path] ?? const MusicTags();
  }
}

MusicTrack makeTrack(
  int i, {
  String? title,
  int size = 1000,
  int modified = 5000,
}) {
  return MusicTrack(
    path: 'C:\\music\\track$i.mp3',
    title: title ?? 'Song $i',
    artist: 'Artist ${i % 2}',
    album: 'Album X',
    folder: 'Music',
    trackNumber: i + 1,
    duration: const Duration(minutes: 3),
    sizeBytes: size + i,
    modifiedMs: modified + i,
    firstSeenMs: 1700000000000 + i * 1000,
  );
}

Future<(MusicPlayerRepository, FakeMusicBackend, Directory)> makeRepo({
  FakeSource? source,
  FakeTagReader? tagReader,
  Directory? dir,
}) async {
  final directory = dir ?? await Directory.systemTemp.createTemp('music_test_');
  final backend = FakeMusicBackend();
  final repo = MusicPlayerRepository(
    source: source ?? FakeSource(const []),
    store: MusicStore(directoryProvider: () async => directory),
    backend: backend,
    tagReader: (tagReader ?? FakeTagReader()).call,
  );
  await repo.init();
  return (repo, backend, directory);
}


Future<void> deleteTempQuietly(Directory dir) async {
  try {
    await dir.delete(recursive: true);
  } catch (_) {
    // A store write may still be flushing on Windows; a leaked temp dir
    // is harmless, a locked one must not fail the test.
  }
}

void main() {
  group('filename fallback parsing', () {
    test('Artist - Title splits on the separator', () {
      final guess = guessFromFileName('The Artist - Real Title.mp3');
      expect(guess.artist, 'The Artist');
      expect(guess.title, 'Real Title');
    });

    test('a name with no separator is just a title', () {
      final guess = guessFromFileName('Just A Song.flac');
      expect(guess.artist, isNull);
      expect(guess.title, 'Just A Song');
    });

    test('a leading track number is stripped and kept', () {
      final guess = guessFromFileName('03 - Some Artist - Track Name.m4a');
      expect(guess.trackNumber, 3);
      expect(guess.artist, 'Some Artist');
      expect(guess.title, 'Track Name');
    });

    test('extra separators stay in the title', () {
      final guess = guessFromFileName('Artist - Title - Remix.ogg');
      expect(guess.artist, 'Artist');
      expect(guess.title, 'Title - Remix');
    });

    test('underscores read as spaces', () {
      final guess = guessFromFileName('my_downloaded_song.wav');
      expect(guess.title, 'my downloaded song');
    });

    test('a bare number is a title, not a track number', () {
      final guess = guessFromFileName('1989.mp3');
      expect(guess.trackNumber, isNull);
      expect(guess.title, '1989');
    });
  });

  group('queue operations', () {
    late MusicPlayerRepository repo;
    late FakeMusicBackend backend;
    late Directory dir;
    final tracks = [makeTrack(0), makeTrack(1), makeTrack(2)];

    setUp(() async {
      (repo, backend, dir) = await makeRepo();
    });

    tearDown(() async {
      repo.dispose();
      await deleteTempQuietly(dir);
    });

    test('manual next and previous wrap around the queue', () async {
      await repo.playQueue(tracks, 0);
      expect(repo.currentIndex, 0);
      await repo.next();
      expect(repo.currentIndex, 1);
      await repo.next();
      expect(repo.currentIndex, 2);
      await repo.next();
      expect(repo.currentIndex, 0, reason: 'manual next wraps past the end');
      await repo.previous();
      expect(repo.currentIndex, 2, reason: 'manual previous wraps to the last');
      expect(backend.playedPaths.last, tracks[2].path);
    });

    test('previous restarts the track when well into it', () async {
      await repo.playQueue(tracks, 1);
      backend.emitPosition(const Duration(seconds: 30));
      await pumpEventQueue();
      await repo.previous();
      expect(repo.currentIndex, 1);
      expect(backend.seeks, contains(Duration.zero));
    });

    test('removing the current track advances to the next one', () async {
      await repo.playQueue(tracks, 1);
      final playedBefore = backend.playedPaths.length;
      await repo.removeFromQueue(1);
      expect(repo.queue, hasLength(2));
      expect(repo.currentTrack?.path, tracks[2].path);
      expect(backend.playedPaths.length, greaterThan(playedBefore));
      expect(backend.playedPaths.last, tracks[2].path);
      expect(repo.isPlaying, isTrue);
    });

    test('removing a track before the current one keeps the same song', () async {
      await repo.playQueue(tracks, 2);
      final current = repo.currentTrack;
      await repo.removeFromQueue(0);
      expect(repo.currentTrack?.path, current?.path);
      expect(repo.currentIndex, 1);
    });

    test('removing the only track empties the queue and stops', () async {
      await repo.playQueue([tracks[0]], 0);
      await repo.removeFromQueue(0);
      expect(repo.hasQueue, isFalse);
      expect(repo.currentTrack, isNull);
      expect(repo.isPlaying, isFalse);
    });

    test('empty-queue operations are harmless no-ops', () async {
      expect(repo.hasQueue, isFalse);
      await repo.next();
      await repo.previous();
      await repo.togglePlayPause();
      await repo.seek(const Duration(seconds: 5));
      expect(backend.playedPaths, isEmpty);
      expect(repo.currentTrack, isNull);
    });
  });

  group('shuffle', () {
    late MusicPlayerRepository repo;
    late Directory dir;
    final tracks = [for (var i = 0; i < 6; i++) makeTrack(i)];

    setUp(() async {
      (repo, _, dir) = await makeRepo();
    });

    tearDown(() async {
      repo.dispose();
      await deleteTempQuietly(dir);
    });

    test('no track repeats until the whole queue has played once', () async {
      await repo.playQueue(tracks, 0);
      repo.setShuffle(true);
      final visited = <int>[repo.currentIndex];
      for (var i = 0; i < tracks.length - 1; i++) {
        await repo.next();
        visited.add(repo.currentIndex);
      }
      expect(visited.toSet(), hasLength(tracks.length),
          reason: 'one full cycle visits every track exactly once: $visited');
      expect(visited.toSet(), {0, 1, 2, 3, 4, 5});
    });

    test('a new shuffle cycle starts only after exhaustion', () async {
      await repo.playQueue(tracks, 3);
      repo.setShuffle(true);
      final lastOfCycle = repo.currentIndex;
      for (var i = 0; i < tracks.length - 1; i++) {
        await repo.next();
      }
      final before = repo.currentIndex;
      await repo.next();
      expect(repo.currentIndex, isNot(before));
      expect(repo.currentIndex, isNot(lastOfCycle));
    });
  });

  group('repeat modes', () {
    late MusicPlayerRepository repo;
    late FakeMusicBackend backend;
    late Directory dir;
    final tracks = [makeTrack(0), makeTrack(1)];

    setUp(() async {
      (repo, backend, dir) = await makeRepo();
    });

    tearDown(() async {
      repo.dispose();
      await deleteTempQuietly(dir);
    });

    test('repeat one replays the same track on completion', () async {
      await repo.playQueue(tracks, 0);
      repo.setRepeatMode(MusicRepeatMode.one);
      backend.emitComplete();
      await pumpEventQueue();
      expect(repo.currentIndex, 0);
      expect(backend.playedPaths.where((p) => p == tracks[0].path), hasLength(2));
      expect(repo.isPlaying, isTrue);
    });

    test('repeat off stops at the end of the queue', () async {
      await repo.playQueue(tracks, 1);
      repo.setRepeatMode(MusicRepeatMode.off);
      final playedBefore = backend.playedPaths.length;
      backend.emitComplete();
      await pumpEventQueue();
      expect(repo.isPlaying, isFalse);
      expect(repo.currentIndex, 1);
      expect(backend.playedPaths.length, playedBefore);
    });

    test('repeat all wraps on completion', () async {
      await repo.playQueue(tracks, 1);
      repo.setRepeatMode(MusicRepeatMode.all);
      backend.emitComplete();
      await pumpEventQueue();
      expect(repo.currentIndex, 0);
      expect(repo.isPlaying, isTrue);
    });

    test('manual next ignores repeat-one', () async {
      await repo.playQueue(tracks, 0);
      repo.setRepeatMode(MusicRepeatMode.one);
      await repo.next();
      expect(repo.currentIndex, 1);
    });
  });

  group('cannot play', () {
    test('a backend failure marks the track unplayable', () async {
      final (repo, backend, dir) = await makeRepo();
      addTearDown(() async {
        repo.dispose();
        await deleteTempQuietly(dir);
      });
      final bad = makeTrack(9, title: 'Broken');
      backend.failPaths.add(bad.path);
      await repo.playQueue([bad], 0);
      expect(repo.isPlaying, isFalse);
      expect(repo.isUnplayable(bad.path), isTrue);
      expect(repo.playbackErrorPath, bad.path);
    });
  });

  group('library cache', () {
    test('unchanged files skip the tag reader; changed files re-read', () async {
      final dir = await Directory.systemTemp.createTemp('music_cache_');
      addTearDown(() => deleteTempQuietly(dir));
      final path = 'C:\\music\\tagged.mp3';
      var modified = 1000;
      final source = FakeSource([]);
      final reader = FakeTagReader();
      reader.byPath[path] = const MusicTags(title: 'Tagged Title', artist: 'Tagged Artist');

      MusicFileEntry entry() => MusicFileEntry(
            path: path,
            folder: 'Music',
            sizeBytes: 1234,
            modifiedMs: modified,
          );
      source.entries = [entry()];

      final (repo, _, _) = await makeRepo(source: source, tagReader: reader, dir: dir);
      addTearDown(repo.dispose);

      await repo.initialise(force: true);
      expect(repo.tracks, hasLength(1));
      expect(repo.tracks.single.title, 'Tagged Title');
      expect(reader.calls, 1);
      final firstSeen = repo.tracks.single.firstSeenMs;

      await repo.refresh();
      expect(reader.calls, 1, reason: 'unchanged size+modified hits the cache');

      modified = 2000;
      source.entries = [entry()];
      await repo.refresh();
      expect(reader.calls, 2, reason: 'a changed modified time re-reads tags');
      expect(repo.tracks.single.firstSeenMs, firstSeen,
          reason: 'date added survives a retag');
    });

    test('filename fallback titles an untagged file', () async {
      final dir = await Directory.systemTemp.createTemp('music_fallback_');
      addTearDown(() => deleteTempQuietly(dir));
      final source = FakeSource([
        MusicFileEntry(
          path: 'C:\\music\\Some Artist - Some Title.wav',
          folder: 'Music',
          sizeBytes: 999,
          modifiedMs: 42,
        ),
      ]);
      final (repo, _, _) = await makeRepo(source: source, dir: dir);
      addTearDown(repo.dispose);
      await repo.initialise(force: true);
      expect(repo.tracks.single.title, 'Some Title');
      expect(repo.tracks.single.artist, 'Some Artist');
    });
  });

  group('playlists', () {
    test('create, add, reorder, remove, rename, delete', () async {
      final (repo, _, dir) = await makeRepo();
      addTearDown(() async {
        repo.dispose();
        await deleteTempQuietly(dir);
      });
      repo.debugSeedTracks([makeTrack(0), makeTrack(1), makeTrack(2)]);
      final a = makeTrack(0).path;
      final b = makeTrack(1).path;
      final c = makeTrack(2).path;

      final playlist = repo.createPlaylist('Favourites');
      repo.addToPlaylist(playlist.id, a);
      repo.addToPlaylist(playlist.id, b);
      repo.addToPlaylist(playlist.id, c);
      repo.addToPlaylist(playlist.id, a);
      expect(playlist.trackPaths, [a, b, c], reason: 'duplicates are refused');

      repo.moveInPlaylist(playlist.id, 0, 2);
      expect(playlist.trackPaths, [b, c, a]);

      repo.removeFromPlaylist(playlist.id, c);
      expect(playlist.trackPaths, [b, a]);

      repo.renamePlaylist(playlist.id, 'Best of');
      expect(repo.playlistById(playlist.id)?.name, 'Best of');

      repo.deletePlaylist(playlist.id);
      expect(repo.playlistById(playlist.id), isNull);
    });

    test('playlist JSON round-trips through the store', () async {
      final dir = await Directory.systemTemp.createTemp('music_pl_');
      addTearDown(() => deleteTempQuietly(dir));
      final (repo, _, _) = await makeRepo(dir: dir);
      repo.debugSeedTracks([makeTrack(0), makeTrack(1)]);
      final playlist = repo.createPlaylist('Round Trip');
      repo.addToPlaylist(playlist.id, makeTrack(0).path);
      repo.addToPlaylist(playlist.id, makeTrack(1).path);
      await repo.store.save(flush: true);
      repo.dispose();

      final store2 = MusicStore(directoryProvider: () async => dir);
      await store2.load();
      expect(store2.playlists, hasLength(1));
      expect(store2.playlists.single.name, 'Round Trip');
      expect(store2.playlists.single.trackPaths,
          [makeTrack(0).path, makeTrack(1).path]);
      expect(store2.cache[makeTrack(0).path]?.title, 'Song 0');
      store2.dispose();
    });
  });

  group('persistence', () {
    test('queue, position and volume restore paused', () async {
      final dir = await Directory.systemTemp.createTemp('music_restore_');
      addTearDown(() => deleteTempQuietly(dir));
      final tracks = [makeTrack(0), makeTrack(1), makeTrack(2)];

      final (repo1, backend1, _) = await makeRepo(dir: dir);
      repo1.debugSeedTracks(tracks);
      await repo1.playQueue(tracks, 1);
      backend1.emitPosition(const Duration(seconds: 42));
      await pumpEventQueue();
      repo1.setVolume(0.4);
      await repo1.pause();
      await repo1.savePlaybackNow();
      repo1.dispose();

      final (repo2, backend2, _) = await makeRepo(dir: dir);
      addTearDown(repo2.dispose);
      expect(repo2.queue.map((t) => t.path), tracks.map((t) => t.path));
      expect(repo2.currentIndex, 1);
      expect(repo2.currentTrack?.title, 'Song 1');
      expect(repo2.isPlaying, isFalse,
          reason: 'restored queues start paused, never auto-playing');
      expect(repo2.position, const Duration(seconds: 42));
      expect(repo2.volume, 0.4);
      expect(backend2.playedPaths, isEmpty);
    });
  });

  group('widget', () {
    testWidgets('library page lists tracks and plays the tapped one', (tester) async {
      late Directory dir;
      late MusicPlayerRepository repo;
      late FakeMusicBackend backend;
      await tester.runAsync(() async {
        dir = await Directory.systemTemp.createTemp('music_widget_');
        backend = FakeMusicBackend();
        repo = MusicPlayerRepository(
          source: FakeSource(const []),
          store: MusicStore(directoryProvider: () async => dir),
          backend: backend,
          tagReader: FakeTagReader().call,
        );
        await repo.init();
        repo.debugSeedTracks([
          makeTrack(0, title: 'Alpha Song'),
          makeTrack(1, title: 'Second Song'),
          makeTrack(2, title: 'Third Song'),
        ]);
      });

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          theme: LumaTheme.from(Brightness.dark, null, LumaThemeStyle.standard),
          home: MusicPlayerScope(
            repository: repo,
            child: const Scaffold(body: MusicPlayerPage()),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Alpha Song'), findsOneWidget);
      expect(find.text('Second Song'), findsOneWidget);
      expect(find.text('Third Song'), findsOneWidget);

      await tester.tap(find.text('Second Song'));
      await tester.pump();
      expect(repo.currentTrack?.title, 'Second Song');
      expect(backend.playedPaths, contains(makeTrack(1).path));

      // Search narrows the library list (the now-playing bar still shows
      // the current track by design).
      await tester.enterText(find.byType(TextField), 'Alpha');
      await tester.pump();
      expect(find.text('Alpha Song'), findsOneWidget);
      expect(find.text('Third Song'), findsNothing);

      // The mini-player renders the same current track outside the page.
      final mini = MusicMiniPlayer(
        repository: repo,
        store: repo.store,
        onOpenFullPlayer: () {},
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          theme: LumaTheme.from(Brightness.dark, null, LumaThemeStyle.standard),
          home: Scaffold(body: Column(children: [const Spacer(), mini])),
        ),
      );
      await tester.pump();
      expect(find.text('Second Song'), findsOneWidget);

      await tester.runAsync(() async {
        repo.dispose();
        await deleteTempQuietly(dir);
      });
      await tester.pump();
    });
  });
}
