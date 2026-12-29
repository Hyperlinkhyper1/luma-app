import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:luma/features/plugins/installed/homescreen_editor/homescreen_live.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/homescreen_models.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/homescreen_repository.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/logic/sky.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/logic/snapping.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/logic/templates.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/logic/weather_service.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/ui/target_picker.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/view/symbols.dart';
import 'package:luma/features/plugins/installed/homescreen_editor/view/taskbar_view.dart';

const _screen = Size(1536, 864);

HomeLayout _template(HomeTemplate template) =>
    buildTemplate(template, _screen, nameOf: (symbol) => symbol);

void main() {
  group('layout', () {
    test('survives being saved', () {
      for (final template in HomeTemplate.values) {
        final json = _template(template).toJson();
        expect(HomeLayout.fromJson(json).toJson(), json);
      }
    });

    test('a taskbar from before this choice replaces the Windows one', () {
      expect(TaskbarConfig.fromJson({'enabled': true}).staysVisible, isTrue);
      final beside = TaskbarConfig.fromJson({'replacesWindows': false});
      expect(beside.staysVisible, isFalse);
      expect(TaskbarConfig.fromJson(beside.toJson()).replacesWindows, isFalse);
    });

    test('leaves out a widget this version does not know', () {
      final layout = HomeLayout.fromJson({
        'items': [
          {
            'id': 'a',
            'widget': {'type': 'from the future'},
          },
          {
            'id': 'b',
            'widget': {'type': 'clock'},
          },
        ],
      });
      expect(layout.items.single.id, 'b');
    });

    test('templates fit on the screen and use symbols that exist', () {
      for (final template in HomeTemplate.values) {
        final layout = _template(template);
        for (final item in layout.items) {
          expect(fitOnScreen(item.rect, _screen), item.rect);
          for (final layer in item.shortcut?.icon.layers ?? <IconLayer>[]) {
            expect(kSymbols, contains(layer.value));
          }
        }
        for (final a in layout.items) {
          for (final b in layout.items) {
            if (a.id != b.id) expect(a.rect.overlaps(b.rect), isFalse);
          }
        }
      }
    });
  });

  group('snapping', () {
    test('lines up with another item before the grid', () {
      const other = Rect.fromLTWH(103, 200, 50, 50);
      final snap = snapMove(const Rect.fromLTWH(106, 400, 50, 50), [
        other,
      ], _screen);
      expect(snap.offset.dx, 103);
      expect(snap.guideX, 103);
    });

    test('uses the grid when nothing is near, and stays on the screen', () {
      final free = snapMove(
        const Rect.fromLTWH(304, 297, 51, 51),
        const [],
        _screen,
      );
      expect(free.offset, const Offset(300, 300));
      expect(free.guideX, isNull);
      final outside = snapMove(
        const Rect.fromLTWH(-80, 2000, 50, 50),
        const [],
        _screen,
      );
      expect(outside.offset, const Offset(0, 814));
    });

    test('a new item gets a place of its own', () {
      final taken = [const Rect.fromLTWH(40, 40, 64, 64)];
      final place = freePlace(const Size(64, 64), taken, _screen);
      expect((place & const Size(64, 64)).overlaps(taken.single), isFalse);
    });
  });

  group('sky', () {
    test('knows a new and a full moon', () {
      expect(
        moonLight(moonPhase(DateTime.utc(2025, 1, 29, 12, 36))),
        lessThan(0.02),
      );
      expect(
        moonLight(moonPhase(DateTime.utc(2025, 1, 13, 22, 27))),
        greaterThan(0.97),
      );
    });

    test('calendar starts the week where it is asked to', () {
      final month = DateTime(2026, 10);
      expect(
        calendarDays(month, mondayFirst: false).first,
        DateTime(2026, 9, 27),
      );
      expect(
        calendarDays(month, mondayFirst: true).first,
        DateTime(2026, 9, 28),
      );
    });
  });

  group('taskbar', () {
    RunningWindow window(int handle, String program, {bool active = false}) =>
        RunningWindow(
          handle: handle,
          title: 'window $handle',
          program: program,
          active: active,
        );

    test('puts open windows with their pin', () {
      final bar = TaskbarConfig(
        pins: [
          HomeShortcut(
            name: 'Google Chrome',
            target: r'shell:AppsFolder\Chrome',
            icon: IconDesign.symbol('globe'),
          ),
          HomeShortcut(
            name: 'Notepad',
            target: r'shell:AppsFolder\Microsoft.WindowsNotepad_8wekyb!App',
            icon: IconDesign.symbol('note'),
          ),
        ],
      );
      final buttons = barButtons(
        bar,
        HomeLive(
          windows: [
            window(1, r'C:\Program Files\Google\Chrome\chrome.exe'),
            window(
              2,
              r'C:\Program Files\Google\Chrome\chrome.exe',
              active: true,
            ),
            window(3, r'C:\Windows\Notepad.exe'),
            window(4, r'C:\Other\other.exe'),
          ],
        ),
      );
      expect(buttons, hasLength(3));
      expect(buttons[0].windows.map((window) => window.handle), [1, 2]);
      expect(buttons[0].active, isTrue);
      expect(buttons[1].windows.single.handle, 3);
      expect(buttons[2].pin, isNull);
    });

    test('every design stays on the screen, however many windows are open', () {
      final live = HomeLive(
        windows: [for (var i = 0; i < 80; i++) window(i, 'C:\\$i.exe')],
      );
      for (final design in TaskbarDesign.values) {
        for (final atTop in [false, true]) {
          final bar = TaskbarConfig(design: design, atTop: atTop);
          final metrics = TaskbarMetrics(bar, live, _screen);
          for (final part in metrics.parts) {
            expect(part.left, greaterThanOrEqualTo(0), reason: design.name);
            expect(part.right, lessThanOrEqualTo(_screen.width));
            expect(part.top, greaterThanOrEqualTo(0));
            expect(part.bottom, lessThanOrEqualTo(_screen.height));
            expect(
              atTop ? part.bottom : _screen.height - part.top,
              lessThanOrEqualTo(metrics.reserved),
            );
          }
        }
      }
    });
  });

  test('a playing song counts on, but not past its end', () {
    const song = MediaNow(
      title: 'a',
      playing: true,
      position: Duration(seconds: 10),
      length: Duration(seconds: 20),
      measuredAt: 1000,
    );
    DateTime at(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);
    expect(song.at(at(4000)), const Duration(seconds: 13));
    expect(song.at(at(60000)), const Duration(seconds: 20));
  });

  test('icons lose their premultiplied edges and swap to RGB', () {
    final png = encodeIcon((
      width: 2,
      height: 1,
      pixels: Uint8List.fromList([0, 0, 128, 128, 255, 0, 0, 255]),
    ));
    final icon = img.decodePng(png)!;
    expect(icon.getPixel(0, 0).r, 255);
    expect(icon.getPixel(0, 0).a, 128);
    expect(icon.getPixel(1, 0).b, 255);
  });

  test('only web addresses count as a website', () {
    expect(isWebAddress('https://luma-app.cc'), isTrue);
    expect(isWebAddress('file:///C:/a.exe'), isFalse);
    expect(isWebAddress(r'C:\Windows\explorer.exe'), isFalse);
    expect(shortcutName(r'C:\Games\Portal.lnk'), 'Portal');
    expect(shortcutName(r'C:\Docs\plan.docx'), 'plan.docx');
  });

  test('weather is asked for with nothing but the place', () async {
    late Uri asked;
    final service = WeatherService(
      client: MockClient((request) async {
        asked = request.url;
        return http.Response(
          '{"current":{"temperature_2m":21.6,"weather_code":61,"is_day":1},'
          '"daily":{"temperature_2m_max":[24],"temperature_2m_min":[15.5],'
          '"precipitation_probability_max":[null]}}',
          200,
        );
      }),
    );
    const data = HomeWidgetData(
      type: HomeWidgetType.weather,
      latitude: 52.3740,
      longitude: 4.8897,
    );
    final weather = await service.current(data.weatherKey!);
    expect(asked.host, 'api.open-meteo.com');
    expect(asked.queryParameters['latitude'], '52.37');
    expect(weatherKind(weather.code), WeatherKind.rain);
    expect(weather.rainChance, 0);
  });

  group('repository', () {
    late Directory folder;
    setUp(() => folder = Directory.systemTemp.createTempSync('homescreen'));
    tearDown(() => folder.deleteSync(recursive: true));

    test('undoes a whole drag at once and reads back what it saved', () async {
      final repository = HomescreenRepository(folder: folder);
      await repository.load();
      repository.edit((_) => _template(HomeTemplate.evening));
      final id = repository.layout.items.first.id;
      final start = repository.layout.items.first.rect;
      for (var i = 0; i < 5; i++) {
        repository.updateItem(
          id,
          (item) => item.copyWith(rect: item.rect.shift(const Offset(10, 0))),
          merge: 'move $id',
        );
      }
      repository.undo();
      expect(repository.layout.item(id)!.rect, start);
      repository.redo();
      expect(repository.layout.item(id)!.rect.left, start.left + 50);
      repository.enabled = true;
      await repository.save();

      final again = HomescreenRepository(folder: folder);
      await again.load();
      expect(again.enabled, isTrue);
      expect(again.layout.toJson(), repository.layout.toJson());
    });

    test('keeps a file it cannot read', () async {
      File('${folder.path}/layout.json').writeAsStringSync('{broken');
      final repository = HomescreenRepository(folder: folder);
      await repository.load();
      expect(repository.loaded, isTrue);
      expect(
        File('${folder.path}/layout.json.unreadable').readAsStringSync(),
        '{broken',
      );
    });
  });
}
