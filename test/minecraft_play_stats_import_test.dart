import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/external_instance_import.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/external_play_stats.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/activity_page.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/playing_as_panel.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/stats_import_dialog.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/security/secure_secret_store.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/theme/luma_theme.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

String _p(Directory base, String relative) =>
    '${base.path}${Platform.pathSeparator}'
    '${relative.replaceAll('/', Platform.pathSeparator)}';

Future<void> _write(Directory base, String relative, Object content) async {
  final file = File(_p(base, relative));
  await file.parent.create(recursive: true);
  await file.writeAsString(content is String ? content : jsonEncode(content));
}

/// A Modrinth App database with only the columns that matter here. Rows are
/// name, folder, created, last played, reported and not yet reported seconds.
void _modrinthDb(
  Directory root,
  List<(String, String, int, int?, int, int)> rows, {
  String table = 'instances',
}) {
  root.createSync(recursive: true);
  final db = sqlite.sqlite3.open(_p(root, 'app.db'));
  db.execute(
    'CREATE TABLE $table (name TEXT, path TEXT, created INTEGER, '
    'last_played INTEGER, submitted_time_played INTEGER, '
    'recent_time_played INTEGER)',
  );
  for (final (name, path, created, played, submitted, recent) in rows) {
    db.execute('INSERT INTO $table VALUES (?, ?, ?, ?, ?, ?)', [
      name,
      path,
      created,
      played,
      submitted,
      recent,
    ]);
  }
  db.close();
}

ExternalPlayStats _stats(
  String key,
  int seconds, {
  ExternalLauncher launcher = ExternalLauncher.modrinth,
  DateTime? last,
}) => ExternalPlayStats(
  launcher: launcher,
  sourceKey: key,
  name: 'Pack $key',
  playTimeSeconds: seconds,
  lastPlayedAt: last,
);

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  group('reading other launchers', () {
    late Directory temp;
    setUp(
      () async =>
          temp = await Directory.systemTemp.createTemp('luma-play-stats-'),
    );
    tearDown(() => temp.delete(recursive: true));

    test('Modrinth adds reported and unreported time per instance', () async {
      final root = Directory(_p(temp, 'ModrinthApp'));
      _modrinthDb(root, [
        ('Short', 'Short', 100, null, 60, 0),
        ('H4 Smp', 'H4 Smp', 200, 1797897254, 729344, 56),
        ('Never', 'Never', 300, null, 0, 0),
      ]);
      final found = await ExternalPlayStatsScanner.scanFolder(root);
      final stats = found.single;
      expect(stats.launcher, ExternalLauncher.modrinth);
      expect(stats.unreadable, isFalse);
      expect(stats.instances.map((i) => i.name), ['H4 Smp', 'Short']);
      expect(stats.instances.first.playTimeSeconds, 729400);
      expect(
        stats.instances.first.lastPlayedAt,
        DateTime.fromMillisecondsSinceEpoch(1797897254000),
      );
      expect(stats.playTimeSeconds, 729460);
    });

    test('the older Modrinth profiles table gives the same key', () async {
      final before = Directory(_p(temp, 'before'));
      final after = Directory(_p(temp, 'after'));
      _modrinthDb(before, [('Old', 'Pack', 5, null, 90, 0)], table: 'profiles');
      _modrinthDb(after, [('Renamed', 'Pack', 5, null, 120, 0)]);
      final merged = ExternalPlayStatsScanner.merge([
        ...await ExternalPlayStatsScanner.scanFolder(before),
        ...await ExternalPlayStatsScanner.scanFolder(after),
      ]);
      expect(merged.single.instances.single.name, 'Renamed');
      expect(merged.single.playTimeSeconds, 120);
    });

    test('a broken Modrinth database is reported, not taken as empty', () async {
      final root = Directory(_p(temp, 'ModrinthApp'));
      await _write(root, 'app.db', 'this is not a database at all' * 40);
      final found = await ExternalPlayStatsScanner.scanFolder(root);
      expect(found.single.unreadable, isTrue);
      expect(found.single.instances, isEmpty);
    });

    test('Prism counts in seconds, in the folder its settings name', () async {
      final root = Directory(_p(temp, 'Prism'));
      await _write(root, 'prismlauncher.cfg', '[General]\nInstanceDir=games\n');
      await _write(
        root,
        'games/a/instance.cfg',
        '[General]\nname=Long One\ntotalTimePlayed=7200\nlastLaunchTime=1700000000000\n',
      );
      await _write(root, 'games/b/instance.cfg', 'totalTimePlayed=30\n');
      await _write(root, 'games/c/instance.cfg', 'totalTimePlayed=-5\n');
      final stats = (await ExternalPlayStatsScanner.scanFolder(root)).single;
      expect(stats.launcher, ExternalLauncher.prism);
      expect(stats.instances.map((i) => i.name), ['Long One', 'b']);
      expect(stats.playTimeSeconds, 7230);
      expect(
        stats.instances.first.lastPlayedAt,
        DateTime.fromMillisecondsSinceEpoch(1700000000000),
      );
    });

    test('MultiMC is told apart from Prism, also from its instances folder', () async {
      final root = Directory(_p(temp, 'MultiMC'));
      await _write(root, 'multimc.cfg', '');
      await _write(root, 'instances/a/instance.cfg', 'totalTimePlayed=60\n');
      for (final picked in [root, Directory(_p(root, 'instances'))]) {
        final stats = (await ExternalPlayStatsScanner.scanFolder(picked)).single;
        expect(stats.launcher, ExternalLauncher.multiMc);
        expect(stats.playTimeSeconds, 60);
      }
    });

    test('CurseForge counts in milliseconds and writes never as year 1', () async {
      final root = Directory(_p(temp, 'Instances'));
      await _write(root, 'One/minecraftinstance.json', {
        'name': 'One',
        'guid': 'ABC-1',
        'timePlayed': 573719250,
        'lastPlayed': '2026-08-16T13:20:13.616Z',
      });
      await _write(root, 'Two/minecraftinstance.json', {
        'name': 'Two',
        'timePlayed': 60000,
        'lastPlayed': '0001-01-01T00:00:00',
      });
      await _write(root, 'Old/minecraftinstance.json', {
        'name': 'From before CurseForge kept playtime',
        'playedCount': 81,
      });
      final stats = (await ExternalPlayStatsScanner.scanFolder(root)).single;
      expect(stats.launcher, ExternalLauncher.curseForge);
      expect(stats.instances.map((i) => i.name), ['One', 'Two']);
      expect(stats.instances.first.playTimeSeconds, 573719);
      expect(stats.instances.first.sourceKey, 'abc-1');
      expect(
        stats.instances.first.lastPlayedAt?.toUtc(),
        DateTime.utc(2026, 8, 16, 13, 20, 13, 616),
      );
      expect(stats.instances.last.lastPlayedAt, isNull);
    });

    test('ATLauncher is found but has nothing to import', () async {
      await _write(temp, 'ATLauncher/instances/A/instance.json', {
        'id': '1.20.1',
        'launcher': {'name': 'A', 'numPlays': 4},
      });
      final found = await ExternalPlayStatsScanner.scanAll({
        'USERPROFILE': temp.path,
        'HOME': temp.path,
      });
      expect(found.single.launcher, ExternalLauncher.atLauncher);
      expect(found.single.instances, isEmpty);
      expect(found.single.unreadable, isFalse);
    }, skip: Platform.isMacOS);

    test('an unrelated folder gives nothing', () async {
      await _write(temp, 'Pictures/holiday/notes.txt', 'x');
      expect(
        await ExternalPlayStatsScanner.scanFolder(
          Directory(_p(temp, 'Pictures')),
        ),
        isEmpty,
      );
    });
  });

  group('kept by luma', () {
    late Directory secrets;
    late MinecraftLauncherDatabase db;
    late MinecraftLauncherRepository repository;

    setUp(() async {
      StorageGuard.instance = StorageGuardService();
      FlutterSecureStorage.setMockInitialValues({});
      secrets = await Directory.systemTemp.createTemp('luma-play-secrets-');
      db = MinecraftLauncherDatabase(NativeDatabase.memory());
      repository = MinecraftLauncherRepository(
        db,
        secretStore: SecureSecretStore(storageDir: secrets),
      );
    });
    tearDown(() async {
      StorageGuard.instance.dispose();
      await db.close();
      await secrets.delete(recursive: true);
    });

    Future<Map<String, int>> kept() async => {
      for (final row in await repository.watchImportedStats().first)
        row.sourceKey: row.playTimeSeconds,
    };

    test('importing again updates instead of counting twice', () async {
      await repository.importStats([_stats('a', 100), _stats('b', 50)]);
      await repository.importStats([_stats('a', 100), _stats('b', 80)]);
      expect(await kept(), {'a': 100, 'b': 80});
    });

    test('hours the other launcher forgot stay counted', () async {
      await repository.importStats([_stats('a', 100), _stats('gone', 40)]);
      await repository.importStats([_stats('a', 5)]);
      expect(await kept(), {'a': 100, 'gone': 40});
    });

    test('the same key in two launchers is two instances', () async {
      await repository.importStats([
        _stats('a', 100),
        _stats('a', 7, launcher: ExternalLauncher.prism),
      ]);
      expect(await repository.watchImportedStats().first, hasLength(2));
      await repository.removeImportedStats(ExternalLauncher.modrinth.name);
      final left = (await repository.watchImportedStats().first).single;
      expect(left.launcher, 'prism');
      expect(left.playTimeSeconds, 7);
    });

    test('an instance of luma keeps its own playtime', () async {
      final id = await repository.createInstance(name: 'A', versionId: '26.2');
      await repository.importStats([_stats('a', 100)]);
      final instance = (await repository.watchInstance(id).first)!;
      expect(instance.totalPlayTimeSeconds, 0);
    });

    test('the game hears about all instances together', () async {
      final previous = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _SupportPaths(secrets.path);
      addTearDown(() => PathProviderPlatform.instance = previous);
      final own = await repository.createInstance(name: 'A', versionId: '26.2');
      await repository.createInstance(
        name: 'Gone',
        versionId: '26.2',
        linkedDir: '${secrets.path}${Platform.pathSeparator}gone',
      );
      await repository.importStats([_stats('a', 100)]);
      final totals = await repository.launcherTotals();
      expect(totals.instances, 2);
      expect(totals.playTimeSeconds, 100);
      expect(totals.launches, 0);
      expect(
        totals.saves.single,
        endsWith([own, 'saves'].join(Platform.pathSeparator)),
      );
    });
  });

  group('screens', () {
    late _FakeRepository repository;
    setUp(() => repository = _FakeRepository());

    Widget app(Widget home) => MaterialApp(
      theme: LumaTheme.light,
      localizationsDelegates: L.localizationsDelegates,
      supportedLocales: L.supportedLocales,
      home: home,
    );

    testWidgets('the dialog imports only what is ticked', (tester) async {
      int? imported;
      await tester.pumpWidget(
        app(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async => imported = await showDialog<int>(
                  context: context,
                  builder: (_) => StatsImportDialog(
                    repository: repository,
                    scan: () async => [
                      const ExternalLauncherStats(
                        ExternalLauncher.atLauncher,
                        [],
                      ),
                      ExternalLauncherStats(ExternalLauncher.modrinth, [
                        _stats('a', 7200),
                        _stats('b', 1800),
                      ]),
                      ExternalLauncherStats(ExternalLauncher.prism, [
                        _stats('c', 60, launcher: ExternalLauncher.prism),
                      ]),
                      const ExternalLauncherStats(
                        ExternalLauncher.curseForge,
                        [],
                        unreadable: true,
                      ),
                    ],
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('ATLauncher doesn’t save playtime'), findsOneWidget);
      expect(
        find.text('Couldn’t read its data. Close CurseForge and try again.'),
        findsOneWidget,
      );
      expect(find.text('2 instances with playtime'), findsOneWidget);
      expect(find.text('2h 30m'), findsOneWidget);

      await tester.tap(find.text('Prism Launcher'));
      await tester.pump();
      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      expect(imported, 9000);
      expect(repository.imported.map((i) => i.sourceKey), ['a', 'b']);
    });

    testWidgets('nothing found leaves nothing to import', (tester) async {
      await tester.pumpWidget(
        app(
          Scaffold(
            body: StatsImportDialog(
              repository: repository,
              scan: () async => const [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No other launchers found'), findsOneWidget);
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
    });

    testWidgets('Activity shows imported time without any luma session', (
      tester,
    ) async {
      repository.rows = [
        _row('a', 7200, last: DateTime(2026, 12, 19)),
        _row('b', 1800),
      ];
      await tester.pumpWidget(app(ActivityPage(repository: repository)));
      await tester.pumpAndSettle();
      expect(find.text('No sessions yet'), findsNothing);
      expect(find.text('Modrinth App'), findsOneWidget);
      expect(find.text('Last played Dec 19, 2026'), findsOneWidget);
      expect(find.text('2h 30m'), findsNWidgets(2));
      expect(find.text('Last 30 days'), findsNothing);
      expect(find.text('Recent sessions'), findsNothing);

      await tester.tap(find.byTooltip('Remove these stats'));
      await tester.pumpAndSettle();
      expect(find.text('Remove the stats from Modrinth App?'), findsOneWidget);
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(repository.removed, ['modrinth']);
    });

    testWidgets('Activity still offers the import when it is empty', (
      tester,
    ) async {
      await tester.pumpWidget(app(ActivityPage(repository: repository)));
      await tester.pumpAndSettle();
      expect(find.text('No sessions yet'), findsOneWidget);
      expect(find.text('Import stats'), findsOneWidget);
    });

    testWidgets('Your stats adds luma and the other launchers up', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      repository.rows = [_row('a', 7200)];
      await tester.pumpWidget(
        app(
          Scaffold(
            body: PlayingAsPanel(
              instances: [_instance('Mine', 3600)],
              repository: repository,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('3h 0m'), findsOneWidget);
      expect(find.text('Other launchers'), findsOneWidget);
      expect(find.text('2h 0m'), findsOneWidget);
      expect(find.text('Pack a'), findsOneWidget);
    });
  });
}

McImportedStat _row(String key, int seconds, {DateTime? last}) =>
    McImportedStat(
      launcher: ExternalLauncher.modrinth.name,
      sourceKey: key,
      name: 'Pack $key',
      playTimeSeconds: seconds,
      lastPlayedAt: last,
    );

McInstance _instance(String name, int seconds) => McInstance(
  id: name,
  name: name,
  versionId: '26.2',
  loader: 'vanilla',
  minMemoryMb: 1024,
  maxMemoryMb: 4096,
  resolutionWidth: 854,
  resolutionHeight: 480,
  fullscreen: false,
  createdAt: DateTime(2026),
  totalPlayTimeSeconds: seconds,
  pinned: false,
);

/// The repository as the screens see it, without a database behind it.
class _FakeRepository implements MinecraftLauncherRepository {
  List<McImportedStat> rows = const [];
  final imported = <ExternalPlayStats>[];
  final removed = <String>[];

  @override
  Stream<List<McImportedStat>> watchImportedStats() => Stream.value(rows);

  @override
  Stream<List<McLaunchHistoryData>> watchSessions() => Stream.value(const []);

  @override
  Stream<List<McInstance>> watchInstances() => Stream.value(const []);

  @override
  Stream<List<McAccount>> watchAccounts() => Stream.value(const []);

  @override
  Future<void> importStats(Iterable<ExternalPlayStats> stats) async =>
      imported.addAll(stats);

  @override
  Future<void> removeImportedStats(String launcher) async =>
      removed.add(launcher);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
