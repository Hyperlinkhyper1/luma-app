import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:luma/features/plugins/installed/homescreen_editor/desktop/homescreen_feed.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/homescreen_live.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/homescreen_models.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/homescreen_page.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/homescreen_repository.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/homescreen_scope.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/logic/templates.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/logic/weather_service.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/native/homescreen_native.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/ui/icon_editor.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/view/clock_builder.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/view/homescreen_view.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/view/taskbar_view.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/ui/fields.dart';
import 'package:luma/theme/luma_theme.dart';

/// Set to a folder to look at what the tests draw.
final _pictures = Platform.environment['HOMESCREEN_PICTURES'];

class _FakeNative implements HomescreenNative {
  @override
  Size screenSize() => const Size(1536, 864);
  @override
  String? wallpaper() => null;
  @override
  ({double top, double bottom}) taskbar() => (top: 0, bottom: 48);
  @override
  void open(String target) {}
  @override
  Future<Map<dynamic, dynamic>?> media(String? coverKey) async => null;
  @override
  Future<void> controlMedia(String action, {double position = 0}) async {}
  @override
  Future<double?> volume() async => 0.5;
  @override
  Future<void> setVolume(double level) async {}
  @override
  Future<List<Map<dynamic, dynamic>>> apps() async => [];
  @override
  Future<Map<dynamic, dynamic>?> icon(String target) async => null;
  @override
  Future<List<Map<dynamic, dynamic>>> windows() async => [];
  @override
  Future<Map<dynamic, dynamic>?> system() async => {'cpu': 0.4, 'memory': 0.6};
  @override
  Future<void> hideDesktopIcons(bool hide) async {}
  @override
  Future<bool> hideTaskbar(
    bool hide, {
    required bool remove,
    required bool ours,
  }) async => hide;
}

class _LoadedRepository extends HomescreenRepository {
  _LoadedRepository()
    : super(native: _FakeNative(), folder: Directory('unused'));

  @override
  bool get loaded => true;
  @override
  Future<void> load() async {}
  @override
  Future<void> save() async {}
}

final _key = GlobalKey();

Widget _app(Widget child, {Locale locale = const Locale('en')}) {
  final theme = LumaTheme.from(Brightness.dark, const Color(0xFFB49DF5));
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme.copyWith(
      textTheme: theme.textTheme.apply(fontFamily: 'Roboto'),
    ),
    locale: locale,
    supportedLocales: L.supportedLocales,
    localizationsDelegates: const [
      L.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    builder: (_, page) => RepaintBoundary(key: _key, child: page),
    home: Scaffold(
      body: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'Roboto'),
        child: child,
      ),
    ),
  );
}

Future<void> _picture(WidgetTester tester, String name) async {
  final folder = _pictures;
  if (folder == null) return;
  await tester.runAsync(() async {
    final boundary =
        _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$folder/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void _size(WidgetTester tester, Size size) {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

const _song = MediaNow(
  title: 'Midnight Signal',
  artist: 'Lumen Park',
  position: Duration(seconds: 102),
  length: Duration(seconds: 248),
  tint: 0xFFB0406A,
  shuffle: true,
);

void main() {
  setUpAll(() async {
    ClockBuilder.fixed = DateTime(2026, 10, 25, 19, 20);
    if (_pictures == null) return;
    final fonts = Directory(
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts',
    );
    Future<ByteData> read(File file) async =>
        ByteData.sublistView(await file.readAsBytes());
    final roboto = FontLoader('Roboto');
    final icons = FontLoader('MaterialIcons');
    for (final file in fonts.listSync().whereType<File>()) {
      final name = file.uri.pathSegments.last.toLowerCase();
      if (name.startsWith('roboto-') && !name.contains('italic')) {
        roboto.addFont(read(file));
      }
      if (name.startsWith('materialicons')) icons.addFont(read(file));
    }
    await roboto.load();
    await icons.load();
  });
  tearDownAll(() => ClockBuilder.fixed = null);

  late _LoadedRepository repository;
  late HomescreenFeed feed;

  void open(WidgetTester tester) {
    repository = _LoadedRepository();
    feed = HomescreenFeed(
      repository,
      weather: WeatherService(
        client: MockClient((_) async => http.Response('', 500)),
      ),
    );
    addTearDown(repository.dispose);
    addTearDown(feed.dispose);
  }

  Widget page({Locale locale = const Locale('en')}) => HomescreenScope(
    repository: repository,
    feed: feed,
    child: _app(const HomescreenPage(), locale: locale),
  );

  /// Also lets the delayed save run.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('a template, a selection and a drag', (tester) async {
    _size(tester, const Size(1360, 800));
    open(tester);
    await tester.pumpWidget(page());
    await tester.pump();
    await tester.tap(find.text('Evening'));
    await tester.pump();
    expect(repository.layout.items, hasLength(13));
    await _picture(tester, 'page');

    final clock = find.byType(HomeItemView).first;
    await tester.drag(clock, const Offset(120, 0), warnIfMissed: false);
    await tester.pump();
    expect(repository.layout.items.first.rect.left, greaterThan(150));
    expect(find.text('Sky'), findsOneWidget);
    await _picture(tester, 'selected');

    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pump();
    expect(repository.layout.items, hasLength(12));
    repository.undo();
    repository.undo();
    expect(repository.layout.items.first.rect.left, 80);
    await close(tester);
  });

  testWidgets('every tab fits in every language, wide and narrow', (
    tester,
  ) async {
    open(tester);
    repository.edit(
      (_) => buildTemplate(
        HomeTemplate.minimal,
        const Size(1536, 864),
        nameOf: (symbol) => symbol,
      ),
    );
    for (final size in const [Size(1280, 760), Size(560, 760)]) {
      _size(tester, size);
      for (final locale in L.supportedLocales) {
        await tester.pumpWidget(page(locale: locale));
        await tester.pump();
        final t = lookupL(locale);
        for (final tab in [
          t.homescreenWidgets,
          t.homescreenTaskbar,
          t.homescreenDesktop,
          t.homescreenShortcuts,
        ]) {
          await tester.tap(find.text(tab).first);
          await tester.pump();
          expect(tester.takeException(), isNull, reason: '$locale $tab $size');
          if (locale.languageCode == 'nl') {
            await _picture(tester, '${size.width.round()}-$tab');
          }
        }
        await close(tester);
      }
    }
  });

  testWidgets('a luma taskbar replaces the one of Windows until told not to', (
    tester,
  ) async {
    _size(tester, const Size(1280, 1600));
    open(tester);
    repository.updateTaskbar((bar) => bar.copyWith(enabled: true));
    await tester.pumpWidget(page());
    await tester.pump();
    await tester.tap(find.text('Taskbar').first);
    await tester.pump();
    expect(repository.layout.taskbar.staysVisible, isTrue);
    expect(find.text('Always visible'), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('Replace the Windows taskbar'),
          matching: find.byType(SwitchField),
        ),
        matching: find.byType(Switch),
      ),
    );
    await tester.pump();
    expect(repository.layout.taskbar.staysVisible, isFalse);
    expect(find.text('Always visible'), findsOneWidget);
    await close(tester);
  });

  testWidgets('every kind of item has settings that fit', (tester) async {
    _size(tester, const Size(1280, 760));
    open(tester);
    for (final type in HomeWidgetType.values) {
      repository.edit(
        (_) => HomeLayout(
          items: [
            HomeItem(
              id: type.name,
              rect: Rect.fromLTWH(200, 200, type.width, type.height),
              widget: HomeWidgetData(type: type),
            ),
          ],
        ),
      );
      await tester.pumpWidget(page());
      await tester.pump();
      await tester.tap(find.byKey(ValueKey(type.name)).first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull, reason: type.name);
      await close(tester);
    }
  });

  testWidgets('the icon editor adds, draws and saves', (tester) async {
    _size(tester, const Size(940, 700));
    open(tester);
    IconDesign? made;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => made = await editIcon(
              context,
              repository,
              HomeShortcut(
                name: 'Paint',
                target: 'mspaint.exe',
                icon: IconDesign.symbol('brush'),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shape').first);
    await tester.pump();
    await tester.tap(find.text('Draw').first);
    await tester.pump();
    final icon = find.byWidgetPredicate(
      (widget) =>
          widget is MouseRegion && widget.cursor == SystemMouseCursors.precise,
    );
    await tester.drag(icon, const Offset(60, 40));
    await tester.pump();
    await _picture(tester, 'icon-editor');
    await tester.tap(find.text('Background').first);
    await tester.pump();
    expect(tester.takeException(), isNull);
    await _picture(tester, 'icon-editor-tile');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(made!.layers.map((layer) => layer.type), [
      IconLayerType.symbol,
      IconLayerType.shape,
      IconLayerType.drawing,
    ]);
    expect(made!.layers.last.strokes.single.points.length, greaterThan(1));
  });

  testWidgets('every widget and taskbar draws at any size', (tester) async {
    const screen = Size(1400, 900);
    _size(tester, screen);
    final live = HomeLive(
      media: _song,
      volume: 0.5,
      cpu: 0.32,
      memory: 0.6,
      battery: 0.8,
      weather: const {
        '1.00,2.00': WeatherNow(
          temperature: 22,
          code: 61,
          day: true,
          high: 24,
          low: 15,
          rainChance: 60,
        ),
      },
      windows: const [
        RunningWindow(handle: 1, title: 'Notes', program: r'C:\b.exe'),
        RunningWindow(
          handle: 2,
          title: 'Browser',
          program: r'C:\globe.exe',
          active: true,
        ),
      ],
    );
    Widget board(double scale) => Stack(
      children: [
        for (final (i, type) in HomeWidgetType.values.indexed)
          Positioned(
            left: 20 + (i % 4) * 340,
            top: 20 + (i ~/ 4) * 260,
            width: type.width * scale,
            height: type.height * scale,
            child: HomeItemView(
              live: live,
              item: HomeItem(
                id: type.name,
                rect: Offset.zero & Size(type.width, type.height) * scale,
                widget: HomeWidgetData(
                  type: type,
                  latitude: 1,
                  longitude: 2,
                  place: 'Seoul',
                  seconds: true,
                ),
              ),
            ),
          ),
      ],
    );
    for (final scale in [0.55, 0.95]) {
      await tester.pumpWidget(_app(board(scale)));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    }
    await _picture(tester, 'widgets');

    final pins = [
      for (final symbol in ['globe', 'folder', 'music'])
        HomeShortcut(
          name: symbol,
          target: symbol,
          icon: IconDesign.symbol(symbol),
        ),
    ];
    for (final size in [34.0, 60.0, 110.0]) {
      await tester.pumpWidget(
        _app(
          ColoredBox(
            color: const Color(0xFF6D8FB5),
            child: Column(
              children: [
                for (final design in TaskbarDesign.values)
                  Expanded(
                    child: TaskbarView(
                      live: live,
                      screen: const Size(1400, 150),
                      bar: TaskbarConfig(
                        design: design,
                        size: size,
                        pins: pins,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'size $size');
      await _picture(tester, 'taskbars-${size.round()}');
    }
  });
}
