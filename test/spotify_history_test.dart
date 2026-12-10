import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:luma/features/plugins/installed/account_overview/spotify_api.dart';
import 'package:luma/features/plugins/installed/account_overview/spotify_history.dart';
import 'package:luma/features/plugins/installed/account_overview/spotify_repository.dart';
import 'package:luma/features/plugins/installed/account_overview/spotify_scope.dart';
import 'package:luma/features/plugins/installed/account_overview/ui/account_shared.dart';
import 'package:luma/features/plugins/installed/account_overview/ui/spotify_tab.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/security/secure_secret_store.dart';
import 'package:luma/theme/luma_theme.dart';

void main() {
  testWidgets('shows imported stats and changes period without signing in', (
    tester,
  ) async {
    final summary = SpotifyHistory.parse(_export(), zip: true);
    final secrets = _MemorySecretStore({
      'account_overview.spotify.local_history': jsonEncode(summary.toJson()),
    });
    final repository = SpotifyRepository(secrets: secrets);
    addTearDown(repository.dispose);
    await repository.load();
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

    expect(find.text('Imported history'), findsOneWidget);
    expect(find.text('Replace import'), findsOneWidget);
    expect(find.text('4 min'), findsOneWidget);
    final playsTile = find.ancestor(
      of: find.text('Music plays'),
      matching: find.byType(AccountStatTile),
    );
    expect(
      find.descendant(of: playsTile, matching: find.text('4')),
      findsOneWidget,
    );
    await tester.tap(find.text('Last 4 weeks'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: playsTile, matching: find.text('2')),
      findsOneWidget,
    );

    await tester.tap(find.text('Remove import'));
    await tester.pumpAndSettle();
    expect(find.text('Import Spotify history'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('combines audio parts and ranks music by actual listening time', () {
    final history = SpotifyHistory.parse(_export(), zip: true);

    expect(history.first, DateTime.utc(2025, 1, 1));
    expect(history.last, DateTime.utc(2026, 12, 1));
    expect(history.all.plays, 4);
    expect(history.all.milliseconds, 270000);
    expect(history.sixMonths.plays, 3);
    expect(history.fourWeeks.plays, 2);
    expect(history.fourWeeks.artists.map((item) => item.name), [
      'Artist B',
      'Artist A',
    ]);
    expect(history.all.tracks.map((item) => item.name), ['Long', 'Short']);
    expect(history.recent.first.name, 'Short');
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
    expect(history.all.minutes, 1);
  });

  test(
    'persists and removes history without a connection or HTTP requests',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      FlutterSecureStorage.setMockInitialValues({});
      var networkRequests = 0;
      SpotifyRepository repository() => SpotifyRepository(
        api: SpotifyApi(
          client: MockClient((_) async {
            networkRequests++;
            throw StateError('Unexpected Spotify request');
          }),
        ),
      );

      final first = repository();
      addTearDown(first.dispose);
      await first.importHistory(_export(), zip: true);
      expect(first.connected, isFalse);
      expect(await first.exportConnection(), isNull);
      await first.importHistory(_export(), zip: true);
      expect(first.history?.all.plays, 4);
      await expectLater(
        first.importHistory(_jsonBytes([]), zip: false),
        throwsFormatException,
      );
      expect(first.history?.all.plays, 4);

      final reopened = repository();
      addTearDown(reopened.dispose);
      await reopened.load();
      expect(reopened.history?.all.milliseconds, 270000);
      expect(reopened.history?.recent.first.name, 'Short');
      await reopened.clearHistory();

      final cleared = repository();
      addTearDown(cleared.dispose);
      await cleared.load();
      expect(cleared.history, isNull);
      expect(networkRequests, 0);
    },
  );
}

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
    _play('2026-11-25', 'Artist B', 'Long', 210000),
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

Map<String, dynamic> _play(String date, String artist, String track, int ms) =>
    {
      'ts': '${date}T00:00:00Z',
      'ms_played': ms,
      'master_metadata_album_artist_name': artist,
      'master_metadata_track_name': track,
      'ip_addr': '192.0.2.1',
    };

Uint8List _jsonBytes(Object data) =>
    Uint8List.fromList(utf8.encode(jsonEncode(data)));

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
