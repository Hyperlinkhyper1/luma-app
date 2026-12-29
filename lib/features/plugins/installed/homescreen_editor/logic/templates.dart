import 'dart:ui';

import '../homescreen_models.dart';
import '../homescreen_repository.dart';

enum HomeTemplate { evening, minimal, retro }

HomeItem _tile(HomeWidgetData data, double x, double y, [double scale = 1]) =>
    HomeItem(
      id: HomescreenRepository.newId(),
      rect: Rect.fromLTWH(
        x,
        y,
        data.type.width * scale,
        data.type.height * scale,
      ),
      widget: data,
    );

/// What is on every PC, with the symbol that also names it.
const _everywhere = [
  ('brush', 'mspaint.exe'),
  ('music', 'shell:My Music'),
  ('image', 'shell:My Pictures'),
  ('document', 'shell:Personal'),
  ('download', 'shell:Downloads'),
  ('code', 'powershell.exe'),
  ('calculate', 'calc.exe'),
  ('settings', 'ms-settings:'),
];

/// A whole homescreen to start from. [weather] keeps the place that was
/// already picked.
HomeLayout buildTemplate(
  HomeTemplate template,
  Size screen, {
  required String Function(String symbol) nameOf,
  HomeWidgetData? weather,
}) {
  HomeShortcut shortcut((String, String) of, int color) => HomeShortcut(
    name: nameOf(of.$1),
    target: of.$2,
    icon: IconDesign.symbol(of.$1, color: color),
  );
  final forecast =
      weather ?? const HomeWidgetData(type: HomeWidgetType.weather);
  switch (template) {
    case HomeTemplate.evening:
      return HomeLayout(
        items: [
          _tile(const HomeWidgetData(type: HomeWidgetType.sky), 80, 80),
          _tile(const HomeWidgetData(type: HomeWidgetType.moon), 210, 80),
          _tile(const HomeWidgetData(type: HomeWidgetType.calendar), 80, 210),
          _tile(forecast, 210, 210),
          for (final (i, app) in _everywhere.indexed)
            HomeItem(
              id: HomescreenRepository.newId(),
              rect: Rect.fromLTWH(
                80 + (i % 4) * 65,
                340 + (i ~/ 4) * 65,
                45,
                45,
              ),
              shortcut: shortcut(app, 0xFF1C1C20),
            ),
          _tile(const HomeWidgetData(type: HomeWidgetType.media), 80, 470),
        ],
        taskbar: const TaskbarConfig(
          enabled: true,
          design: TaskbarDesign.player,
          size: 94,
          radius: 10,
          opacity: 1,
        ),
      );
    case HomeTemplate.minimal:
      const clear = HomeWidgetData(
        type: HomeWidgetType.clock,
        opacity: 0,
        radius: 0,
      );
      return HomeLayout(
        items: [_tile(clear, (screen.width - 480) / 2, 90, 2)],
        taskbar: TaskbarConfig(
          enabled: true,
          opacity: 0.55,
          radius: 20,
          pins: [
            for (final app in _everywhere.take(6)) shortcut(app, 0xFF2B2F3A),
          ],
        ),
      );
    case HomeTemplate.retro:
      const teal = 0xFF2E8B8B;
      return HomeLayout(
        items: [
          for (final (i, app) in _everywhere.take(6).indexed)
            HomeItem(
              id: HomescreenRepository.newId(),
              rect: Rect.fromLTWH(50, 40 + i * 100, 56, 56),
              shortcut: HomeShortcut(
                name: nameOf(app.$1),
                target: app.$2,
                showLabel: true,
                icon: IconDesign(
                  color: 0xFFE9E3D2,
                  radius: 0.06,
                  borderWidth: 0.05,
                  borderColor: 0xFF3A3A3A,
                  layers: [
                    IconLayer(
                      type: IconLayerType.symbol,
                      value: app.$1,
                      color: teal,
                      scale: 0.62,
                    ),
                  ],
                ),
              ),
            ),
          _tile(
            const HomeWidgetData(
              type: HomeWidgetType.calendar,
              background: 0xFFE9E3D2,
              foreground: 0xFF26262B,
              radius: 2,
            ),
            screen.width - 240,
            50,
            1.7,
          ),
        ],
        taskbar: const TaskbarConfig(
          enabled: true,
          design: TaskbarDesign.retro,
          size: 40,
          background: 0xFFC9C5BA,
          foreground: 0xFF1E1E22,
          accent: teal,
          opacity: 1,
        ),
      );
  }
}
