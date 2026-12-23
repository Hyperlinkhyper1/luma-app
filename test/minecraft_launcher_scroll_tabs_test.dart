import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_page.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_scope.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/home_page.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/instance_detail_page.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/launcher_intro.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/launcher_kit.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/library_page.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/section_slide.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

class _Minecraft extends Fake implements MinecraftLauncherRepository {
  final instance = McInstance(
    id: 'test-instance',
    name: 'Test modpack',
    versionId: '26.2',
    loader: 'fabric',
    minMemoryMb: 1024,
    maxMemoryMb: 4096,
    resolutionWidth: 854,
    resolutionHeight: 480,
    fullscreen: false,
    createdAt: DateTime(2026),
    totalPlayTimeSeconds: 0,
    pinned: false,
  );

  @override
  Stream<List<McInstance>> watchInstances() => Stream.value([instance]);

  @override
  Stream<McInstance?> watchInstance(String id) => Stream.value(instance);

  @override
  Stream<List<McLaunchHistoryData>> watchSessions() => Stream.value(const []);

  @override
  Stream<List<McImportedStat>> watchImportedStats() => Stream.value(const []);

  @override
  Stream<List<McAccount>> watchAccounts() => Stream.value(const []);

  @override
  Stream<List<McInstalledMod>> watchInstalledContent(
    String instanceId, {
    String? kind,
  }) => Stream.value(const []);
}

/// A mouse that keeps its own clock, since the pauses between turns of the
/// wheel decide what they do.
class _Wheel {
  _Wheel(this.tester, this.at);
  final WidgetTester tester;
  Offset at;
  final _pointer = TestPointer(1, PointerDeviceKind.mouse);
  Duration _now = const Duration(seconds: 1);

  Future<void> turn(double dy, {int after = 1000}) async {
    _now += Duration(milliseconds: after);
    _pointer.hover(at);
    await tester.sendEventToBinding(
      _pointer.scroll(Offset(0, dy), timeStamp: _now),
    );
    await tester.pump();
  }
}

const _tabs = LauncherSection.tabs;

/// Four pages with the slide and the scrolling of the launcher; Versions is
/// a list of 1000 pixels in a window of 600.
class _Harness extends StatefulWidget {
  const _Harness();

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness>
    with SingleTickerProviderStateMixin {
  late final slide = SectionSlide(vsync: this);
  final list = ScrollController();

  @override
  void dispose() {
    slide.dispose();
    list.dispose();
    super.dispose();
  }

  void _step(int step) {
    final to = _tabs.indexOf(slide.section.value) + step;
    if (to >= 0 && to < _tabs.length) slide.go(_tabs[to]);
  }

  @override
  Widget build(BuildContext context) => ScrollSteps(
    onStep: _step,
    child: SectionSlideView(
      slide: slide,
      pageBuilder: (context, section) => section == LauncherSection.versions
          ? ListView(
              key: ValueKey('page $section'),
              controller: list,
              children: const [SizedBox(height: 1000)],
            )
          : SizedBox.expand(key: ValueKey('page $section')),
    ),
  );
}

void main() {
  Future<(_HarnessState, _Wheel)> harness(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: _Harness()));
    return (
      tester.state<_HarnessState>(find.byType(_Harness)),
      _Wheel(tester, const Offset(400, 300)),
    );
  }

  double top(WidgetTester tester, LauncherSection section) =>
      tester.getTopLeft(find.byKey(ValueKey('page $section'))).dy;

  testWidgets('scrolling down brings the next page up from the bottom', (
    tester,
  ) async {
    final (state, wheel) = await harness(tester);
    await wheel.turn(100);
    expect(state.slide.section.value, LauncherSection.versions);
    expect(top(tester, LauncherSection.home), 0);
    expect(top(tester, LauncherSection.versions), 600);

    await tester.pump(const Duration(milliseconds: 100));
    final home = top(tester, LauncherSection.home);
    expect(home, inExclusiveRange(-600, 0));
    expect(top(tester, LauncherSection.versions), closeTo(home + 600, 0.01));

    await tester.pumpAndSettle();
    expect(top(tester, LauncherSection.versions), 0);
    expect(
      find.byKey(const ValueKey('page LauncherSection.home')),
      findsNothing,
    );

    await wheel.turn(-100);
    await tester.pump(const Duration(milliseconds: 100));
    expect(state.slide.section.value, LauncherSection.home);
    expect(top(tester, LauncherSection.home), inExclusiveRange(-600, 0));
    await tester.pumpAndSettle();
    expect(top(tester, LauncherSection.home), 0);
  });

  testWidgets('a list scrolls to its end before the tab changes', (
    tester,
  ) async {
    final (state, wheel) = await harness(tester);
    await wheel.turn(100);
    await tester.pumpAndSettle();

    await wheel.turn(300);
    await wheel.turn(300, after: 100);
    expect(state.list.offset, 400);
    await wheel.turn(100, after: 100);
    await wheel.turn(100, after: 300);
    expect(state.slide.section.value, LauncherSection.versions);

    await wheel.turn(100);
    expect(state.slide.section.value, LauncherSection.discover);
    await tester.pumpAndSettle();

    await wheel.turn(-100);
    await tester.pumpAndSettle();
    expect(state.slide.section.value, LauncherSection.versions);
    expect(state.list.offset, 400, reason: 'the page was kept');
  });

  testWidgets('one spin of the wheel is one tab, and the ends stay put', (
    tester,
  ) async {
    final (state, wheel) = await harness(tester);
    await wheel.turn(-100);
    expect(state.slide.section.value, LauncherSection.home);

    state.slide.go(LauncherSection.discover);
    await tester.pumpAndSettle();
    await wheel.turn(100);
    for (var i = 0; i < 5; i++) {
      await wheel.turn(100, after: 50);
    }
    expect(state.slide.section.value, LauncherSection.skins);
    await tester.pumpAndSettle();
    await wheel.turn(100);
    expect(state.slide.section.value, LauncherSection.skins);
  });

  testWidgets('turning back halfway carries on from where the pages are', (
    tester,
  ) async {
    final (state, _) = await harness(tester);
    state.slide.go(LauncherSection.versions);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final before = top(tester, LauncherSection.home);
    state.slide.go(LauncherSection.home);
    await tester.pump();
    expect(top(tester, LauncherSection.home), closeTo(before, 0.01));
    await tester.pumpAndSettle();
    expect(top(tester, LauncherSection.home), 0);
  });

  testWidgets('a touchpad swipe is one tab, unless a list takes it', (
    tester,
  ) async {
    final (state, _) = await harness(tester);
    Future<void> swipe(double step) async {
      final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
      await pad.panZoomStart(const Offset(400, 300));
      for (var i = 1; i <= 10; i++) {
        await pad.panZoomUpdate(
          const Offset(400, 300),
          pan: Offset(0, step * i),
        );
        await tester.pump();
      }
      await pad.panZoomEnd();
      await tester.pumpAndSettle();
    }

    await swipe(-30);
    expect(state.slide.section.value, LauncherSection.versions);
    await swipe(-30);
    expect(state.slide.section.value, LauncherSection.versions);
    expect(state.list.offset, greaterThan(0));
    state.list.jumpTo(400);
    await swipe(-30);
    expect(state.slide.section.value, LauncherSection.discover);
  });

  testWidgets('the launcher goes from Home to Versions and back', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final directory = Directory.systemTemp.createTempSync('luma-mc-scroll');
    const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      pathProvider,
      (_) async => directory.path,
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(pathProvider, null);
      directory.deleteSync(recursive: true);
    });

    await tester.pumpWidget(
      MinecraftLauncherScope(
        repository: _Minecraft(),
        child: MaterialApp(
          theme: LumaTheme.dark,
          locale: const Locale('en'),
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          home: const Scaffold(body: MinecraftLauncherPage()),
        ),
      ),
    );
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
    }

    await settle();
    await tester.pump(LauncherIntro.duration);
    await settle();
    final home = find.byType(LauncherHomePage);
    final versions = find.byType(LauncherLibraryPage);
    final wheel = _Wheel(tester, const Offset(600, 30));

    await tester.tap(find.byTooltip('View instance'));
    await settle();
    await wheel.turn(100);
    await settle();
    expect(find.byType(InstanceDetailPage), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await settle();
    expect(home, findsOneWidget);

    wheel.at = const Offset(600, 300);
    await wheel.turn(100);
    await tester.pump(const Duration(milliseconds: 80));
    expect(home, findsOneWidget);
    expect(versions, findsOneWidget);
    await settle();
    expect(home, findsNothing);
    expect(versions, findsOneWidget);
    expect(tester.takeException(), isNull);

    wheel.at = const Offset(600, 30);
    await wheel.turn(-100);
    await settle();
    expect(home, findsOneWidget);
    expect(versions, findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: !Platform.isWindows);
}
