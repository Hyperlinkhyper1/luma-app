import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/home_discover.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/modrinth_api_client.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/home_discover_section.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/launcher_kit.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

class _FakeRepository extends Fake implements MinecraftLauncherRepository {
  @override
  Stream<List<McInstance>> watchInstances() => Stream.value(const []);
}

ModrinthSearchHit _hit(
  String id, {
  String title = 'Fabulously Optimized',
  String description = 'A simple modpack that improves performance.',
  String projectType = 'modpack',
  String? author = 'robotkoer',
  int downloads = 12500000,
  int follows = 48200,
  List<String> displayCategories = const ['optimization'],
}) => ModrinthSearchHit(
  projectId: id,
  slug: id,
  title: title,
  description: description,
  iconUrl: null,
  downloads: downloads,
  follows: follows,
  projectType: projectType,
  categories: displayCategories,
  displayCategories: displayCategories,
  author: author,
  dateModified: DateTime(2026, 1, 1),
  gallery: const [],
  featuredGallery: null,
  color: 0x3BD671,
  clientSide: 'required',
  serverSide: 'optional',
  gameVersions: const ['1.21.4'],
);

Widget _wrap(
  Widget child, {
  void Function(LauncherSection)? onOpenSection,
}) => MaterialApp(
  theme: LumaTheme.dark,
  locale: const Locale('en'),
  localizationsDelegates: L.localizationsDelegates,
  supportedLocales: L.supportedLocales,
  home: Scaffold(
    body: LauncherNav(
      openSection: onOpenSection ?? (_) {},
      newInstance: () {},
      featuredId: ValueNotifier(null),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: child,
      ),
    ),
  ),
);

void main() {
  group('HomeDiscoverFeed', () {
    test('caches per kind until TTL expires or forceRefresh is requested', () async {
      var now = DateTime(2026, 1, 1, 12);
      var calls = 0;
      final feed = HomeDiscoverFeed(
        clock: () => now,
        ttl: const Duration(minutes: 10),
        fetcher: (kind) async {
          calls++;
          return [_hit('$kind-$calls', projectType: kind)];
        },
      );

      final first = await feed.load('modpack');
      expect(calls, 1);
      expect(feed.peek('modpack'), first);

      final second = await feed.load('modpack');
      expect(calls, 1);
      expect(second.first.projectId, first.first.projectId);

      now = now.add(const Duration(minutes: 11));
      expect(feed.peek('modpack'), isNull);
      final afterExpiry = await feed.load('modpack');
      expect(calls, 2);
      expect(afterExpiry.first.projectId, 'modpack-2');

      final forced = await feed.load('modpack', forceRefresh: true);
      expect(calls, 3);
      expect(forced.first.projectId, 'modpack-3');
    });

    test('coalesces concurrent loads and does not cache failures', () async {
      var calls = 0;
      final completer = Completer<List<ModrinthSearchHit>>();
      final feed = HomeDiscoverFeed(
        fetcher: (kind) {
          calls++;
          if (calls == 1) return completer.future;
          return Future.value([_hit('recovered', projectType: kind)]);
        },
      );

      final a = feed.load('mod');
      final b = feed.load('mod');
      expect(calls, 1);

      completer.completeError(Exception('offline'));
      await expectLater(a, throwsException);
      await expectLater(b, throwsException);
      expect(feed.peek('mod'), isNull);

      final recovered = await feed.load('mod');
      expect(calls, 2);
      expect(recovered.first.projectId, 'recovered');
    });
  });

  group('HomeDiscoverSection', () {
    testWidgets('renders modpacks, switches kinds and triggers Browse all', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      LauncherSection? openedSection;
      final feed = HomeDiscoverFeed(
        fetcher: (kind) async {
          if (kind == 'modpack') {
            return [_hit('pack-1', title: 'Fabulously Optimized')];
          }
          return [
            _hit(
              'mod-1',
              title: 'Sodium',
              description: 'Modern rendering engine for Minecraft.',
              projectType: 'mod',
              author: 'jellysquid3',
              downloads: 95000000,
              follows: 120000,
            ),
          ];
        },
      );

      await tester.pumpWidget(
        _wrap(
          HomeDiscoverSection(repository: _FakeRepository(), feed: feed),
          onOpenSection: (section) => openedSection = section,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Fabulously Optimized'), findsOneWidget);
      expect(find.text('by robotkoer'), findsOneWidget);
      expect(find.text('12.5M'), findsOneWidget);
      expect(find.text('Optimization'), findsOneWidget);

      await tester.tap(find.text('Mods'));
      await tester.pumpAndSettle();

      expect(find.text('Sodium'), findsOneWidget);
      expect(find.text('by jellysquid3'), findsOneWidget);
      expect(find.text('95.0M'), findsOneWidget);

      await tester.tap(find.text('Browse all'));
      await tester.pump();
      expect(openedSection, LauncherSection.discover);
    });

    testWidgets('shows retry card on error and recovers on retry', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var fail = true;
      final feed = HomeDiscoverFeed(
        fetcher: (kind) async {
          if (fail) throw ModrinthApiException('offline');
          return [_hit('pack-ok', title: 'Simply Optimized')];
        },
      );

      await tester.pumpWidget(
        _wrap(HomeDiscoverSection(repository: _FakeRepository(), feed: feed)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Retry'), findsOneWidget);

      fail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Simply Optimized'), findsOneWidget);
    });
  });
}
