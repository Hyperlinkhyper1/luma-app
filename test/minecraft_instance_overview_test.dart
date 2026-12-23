import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/session_stats.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/world_season.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_scope.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/instance_detail_page.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/instance_overview_section.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/pixel_kit.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/playtime_landscape.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

class _FakeRepo extends Fake implements MinecraftLauncherRepository {
  _FakeRepo({
    required this.instance,
    this.sessions = const [],
    this.content = const [],
  });

  final McInstance instance;
  final List<McLaunchHistoryData> sessions;
  final List<McInstalledMod> content;

  @override
  Stream<McInstance?> watchInstance(String id) => Stream.value(instance);

  @override
  Stream<List<McInstance>> watchInstances() => Stream.value([instance]);

  @override
  Stream<List<McLaunchHistoryData>> watchSessions() => Stream.value(sessions);

  @override
  Stream<List<McInstalledMod>> watchInstalledContent(
    String instanceId, {
    String? kind,
  }) => Stream.value(
    kind == null ? content : content.where((c) => c.kind == kind).toList(),
  );
}

PlaySession _session(DateTime start, Duration length, {String id = 'a'}) =>
    PlaySession(instanceId: id, start: start, end: start.add(length));

void main() {
  group('SessionStats overview metrics', () {
    test('computes total, daysPlayed, bestStreak, and firstDay', () {
      final now = DateTime(2026, 12, 22, 18);
      final stats = SessionStats([
        _session(DateTime(2026, 12, 1, 10), const Duration(minutes: 30)),
        _session(DateTime(2026, 12, 2, 11), const Duration(minutes: 20)),
        _session(DateTime(2026, 12, 3, 12), const Duration(minutes: 10)),
        _session(DateTime(2026, 12, 21, 14), const Duration(minutes: 15)),
        _session(DateTime(2026, 12, 22, 15), const Duration(minutes: 5)),
      ], now: now);

      expect(stats.total, const Duration(minutes: 80));
      expect(stats.sessionCount, 5);
      expect(stats.daysPlayed, 5);
      expect(stats.streak, 2);
      expect(stats.bestStreak, 3);
      expect(stats.firstDay, DateTime(2026, 12, 1));
    });

    test('splits playtime across hours, weekdays, and months accurately', () {
      // 2026-12-22 is a Tuesday. Session spans 23:30 Tue -> 01:15 Wed.
      final stats = SessionStats([
        _session(
          DateTime(2026, 12, 22, 23, 30),
          const Duration(hours: 1, minutes: 45),
        ),
      ], now: DateTime(2026, 12, 23, 12));

      expect(stats.byHour[23], const Duration(minutes: 30));
      expect(stats.byHour[0], const Duration(minutes: 60));
      expect(stats.byHour[1], const Duration(minutes: 15));
      expect(stats.byHour[2], Duration.zero);

      expect(stats.byWeekday[DateTime.tuesday - 1], const Duration(minutes: 30));
      expect(
        stats.byWeekday[DateTime.wednesday - 1],
        const Duration(minutes: 75),
      );
      expect(stats.byMonth[DateTime.december - 1], const Duration(minutes: 105));
    });

    test('daysInRange covers every day inclusively', () {
      final stats = SessionStats([
        _session(DateTime(2026, 12, 22, 10), const Duration(minutes: 5)),
      ], now: DateTime(2026, 12, 22, 18));

      final single = stats.daysInRange(
        DateTime(2026, 12, 22),
        DateTime(2026, 12, 22),
      );
      expect(single, hasLength(1));
      expect(single.single.played, const Duration(minutes: 5));

      final span = stats.daysInRange(
        DateTime(2026, 12, 20),
        DateTime(2026, 12, 22),
      );
      expect(span.map((d) => d.played), [
        Duration.zero,
        Duration.zero,
        const Duration(minutes: 5),
      ]);
    });

    test('formatCompactPlaytime formats durations cleanly', () {
      expect(formatCompactPlaytime(Duration.zero), '0m');
      expect(formatCompactPlaytime(const Duration(seconds: 42)), '42s');
      expect(formatCompactPlaytime(const Duration(minutes: 5)), '5m');
      expect(formatCompactPlaytime(const Duration(hours: 2)), '2h');
      expect(
        formatCompactPlaytime(const Duration(hours: 1, minutes: 25)),
        '1h 25m',
      );
    });
  });

  group('Overview as Minecraft', () {
    test('levels cost what they cost in the game', () {
      int level(int minutes) =>
          PlaytimeLevel.of(Duration(minutes: minutes)).level;
      expect(level(0), 0);
      expect(level(6), 0);
      expect(level(7), 1);
      expect(level(351), 15);
      expect(level(352), 16);
      expect(level(1394), 29);
      expect(level(1395), 30);
      expect(level(1507), 31);
      expect(level(1628), 32);

      final half = PlaytimeLevel.of(const Duration(minutes: 3, seconds: 30));
      expect(half.progress, 0.5);
      expect(half.toNext, const Duration(minutes: 3, seconds: 30));
    });

    test('seasons turn on the first of the month, and round in the south', () {
      WorldSeason at(int month, int day, {bool southern = false}) =>
          WorldSeason.at(DateTime(2026, month, day), southern: southern);
      expect(at(11, 30), WorldSeason.autumn);
      expect(at(12, 1), WorldSeason.winter);
      expect(at(2, 28), WorldSeason.winter);
      expect(at(3, 1), WorldSeason.spring);
      expect(at(6, 1), WorldSeason.summer);
      expect(at(12, 23, southern: true), WorldSeason.summer);
      expect(at(7, 1, southern: true), WorldSeason.winter);
    });

    test('ping bars follow the game', () {
      int bars(int ms) => McPingBars.barsFor(Duration(milliseconds: ms));
      expect([20, 150, 300, 600, 1000].map(bars), [5, 4, 3, 2, 1]);
    });

    test('the ground is as high as the day was long', () {
      const values = [
        Duration.zero,
        Duration(minutes: 1),
        Duration(hours: 1),
        Duration(hours: 2),
      ];
      double height(int i) => McBlockChart.heightOf(values, i, 150);
      expect(height(0), 0);
      expect(height(1), 5);
      expect(height(2), 75);
      expect(height(3), 150);
    });
  });

  group('InstanceDetailPage overview UI', () {
    late Directory temp;
    late PathProviderPlatform previousPaths;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('luma-mc-overview-');
      previousPaths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _SupportPaths(temp.path);
    });

    tearDown(() {
      PathProviderPlatform.instance = previousPaths;
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });

    final instance = McInstance(
      id: 'cozy',
      name: 'Simply Cozy server',
      versionId: '26.4.1',
      loader: 'fabric',
      minMemoryMb: 1024,
      maxMemoryMb: 4096,
      resolutionWidth: 854,
      resolutionHeight: 480,
      fullscreen: false,
      createdAt: DateTime(2026, 12, 22),
      totalPlayTimeSeconds: 300,
      pinned: false,
    );

    final tuesdayStart = DateTime(2026, 12, 22, 20, 0);
    final sessions = [
      McLaunchHistoryData(
        id: 1,
        instanceId: 'cozy',
        startedAt: tuesdayStart,
        endedAt: tuesdayStart.add(const Duration(minutes: 5)),
        exitCode: 0,
        logFilePath: 'latest.log',
      ),
    ];

    Widget harness(
      Widget child,
      MinecraftLauncherRepository repo, {
      ThemeData? theme,
    }) => MinecraftLauncherScope(
      repository: repo,
      child: MaterialApp(
        theme: theme ?? LumaTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        home: child,
      ),
    );

    testWidgets('shows header, tabs, KPI cards, and interactive charts', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final repo = _FakeRepo(
        instance: instance,
        sessions: sessions,
        content: [
          McInstalledMod(
            id: 1,
            instanceId: 'cozy',
            projectName: 'Sodium',
            fileName: 'sodium.jar',
            enabled: true,
            kind: 'mod',
            installedAt: DateTime(2026, 12, 22),
          ),
          McInstalledMod(
            id: 2,
            instanceId: 'cozy',
            projectName: 'Complementary',
            fileName: 'comp.zip',
            enabled: true,
            kind: 'shader',
            installedAt: DateTime(2026, 12, 22),
          ),
        ],
      );

      await tester.pumpWidget(
        harness(const InstanceDetailPage(instanceId: 'cozy'), repo),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Simply Cozy server'), findsOneWidget);
      expect(find.text('Fabric 26.4.1'), findsOneWidget);
      expect(find.text('Launch'), findsOneWidget);

      for (final tab in const [
        'Logs',
        'Screenshots',
        'Mods',
        'Shaders',
        'Textures',
        'Worlds',
        'Data packs',
        'Settings',
      ]) {
        expect(find.text(tab), findsOneWidget);
      }
      expect(find.text('Overview'), findsNWidgets(2));

      expect(
        find.text('Play history & servers for Simply Cozy server'),
        findsOneWidget,
      );
      expect(find.text('Total playtime'), findsOneWidget);
      expect(find.text('over 1 session'), findsOneWidget);
      expect(find.text('Sessions'), findsOneWidget);
      expect(find.text('Avg / session'), findsOneWidget);
      expect(find.text('Longest session'), findsOneWidget);
      expect(find.text('Day streak'), findsOneWidget);
      expect(find.text('Best streak'), findsOneWidget);
      expect(find.text('Days played'), findsOneWidget);
      expect(find.text('Daily playtime'), findsOneWidget);
      expect(find.text('Playtime by day'), findsOneWidget);
      expect(find.text('All Tuesdays'), findsOneWidget);
      expect(find.text('Every Tuesday you have played, added up'), findsOneWidget);

      // Switch bucket chart between Hour, Month, and Day.
      await tester.ensureVisible(find.text('Hour'));
      await tester.pump();
      await tester.tap(find.text('Hour'));
      await tester.pump();
      expect(find.text('Playtime by hour'), findsOneWidget);

      await tester.ensureVisible(find.text('Month'));
      await tester.pump();
      await tester.tap(find.text('Month'));
      await tester.pump();
      expect(find.text('Playtime by month'), findsOneWidget);

      // Switch Daily playtime preset to 1M and step backward.
      await tester.ensureVisible(find.text('1M'));
      await tester.pump();
      await tester.tap(find.text('1M'));
      await tester.pump();
      await tester.ensureVisible(find.byTooltip('Previous period'));
      await tester.pump();
      await tester.tap(find.byTooltip('Previous period'));
      await tester.pump();
      expect(tester.takeException(), isNull);

      // Dedicated content tabs filter by kind.
      await tester.ensureVisible(find.text('Mods'));
      await tester.pump();
      await tester.tap(find.text('Mods'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Sodium'), findsOneWidget);
      expect(find.text('Complementary'), findsNothing);

      await tester.tap(find.text('Shaders'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Complementary'), findsOneWidget);
      expect(find.text('Sodium'), findsNothing);
    });

    testWidgets('one short session still gets two weeks of landscape', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Future<void> open(List<McLaunchHistoryData> sessions) async {
        final repo = _FakeRepo(instance: instance, sessions: sessions);
        await tester.pumpWidget(
          harness(
            Scaffold(
              body: SingleChildScrollView(
                child: InstanceOverviewSection(
                  key: UniqueKey(),
                  instance: instance,
                  repository: repo,
                  now: DateTime(2026, 12, 23, 13),
                ),
              ),
            ),
            repo,
          ),
        );
        await tester.pump();
        await tester.pump();
      }

      PlaytimeLandscapePainter landscape() => tester
          .widgetList<McBlockChart>(find.byType(McBlockChart))
          .map((c) => c.scene)
          .whereType<PlaytimeLandscapePainter>()
          .single;

      await open(sessions);
      expect(landscape().days, hasLength(14));
      expect(landscape().bestIndex, 12);
      expect(find.text('Best day · Dec 22'), findsOneWidget);
      expect(find.text('Level 0'), findsOneWidget);
      expect(find.text('2m to level 1'), findsOneWidget);
      await tester.tap(find.text('3M'));
      await tester.pump();
      expect(landscape().days, hasLength(14));

      await open(const []);
      expect(landscape().bestIndex, isNull);
      expect(find.text('No sessions yet'), findsOneWidget);
      expect(find.textContaining('Best day'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('adapts cleanly to narrow viewports without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(520, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final repo = _FakeRepo(instance: instance, sessions: sessions);
      await tester.pumpWidget(
        harness(
          Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: InstanceOverviewSection(
                instance: instance,
                repository: repo,
                now: DateTime(2026, 12, 22, 22),
              ),
            ),
          ),
          repo,
          theme: LumaTheme.light,
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Total playtime'), findsOneWidget);
      expect(find.text('Playtime by day'), findsOneWidget);
    });
  });
}
