import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../homescreen_live.dart';
import '../homescreen_models.dart';
import '../homescreen_repository.dart';
import '../view/icon_view.dart';
import '../view/taskbar_view.dart';
import 'fields.dart';
import 'icon_editor.dart';
import 'names.dart';

class TaskbarPanel extends StatelessWidget {
  const TaskbarPanel({
    super.key,
    required this.repository,
    required this.live,
    required this.addMenu,
  });

  final HomescreenRepository repository;
  final HomeLive live;

  /// The buttons that add an app, file, folder or website.
  final Widget Function(ValueChanged<List<HomeShortcut>> onAdded) addMenu;

  void _pins(List<HomeShortcut> Function(List<HomeShortcut> pins) change) =>
      repository.updateTaskbar(
        (bar) => bar.copyWith(pins: change([...bar.pins])),
      );

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final bar = repository.layout.taskbar;
    final player = bar.design == TaskbarDesign.player;
    final loose = const {
      TaskbarDesign.dock,
      TaskbarDesign.islands,
      TaskbarDesign.player,
    }.contains(bar.design);
    void update(
      TaskbarConfig Function(TaskbarConfig) change, [
      String? merge,
    ]) => repository.updateTaskbar(change, merge: merge);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchField(
          label: t.homescreenShowTaskbar,
          value: bar.enabled,
          onChanged: (on) => update((bar) => bar.copyWith(enabled: on)),
        ),
        if (bar.enabled)
          SwitchField(
            label: t.homescreenReplaceTaskbar,
            hint: t.homescreenReplaceTaskbarHint,
            value: bar.replacesWindows,
            onChanged: (on) =>
                update((bar) => bar.copyWith(replacesWindows: on)),
          ),
        FieldTitle(t.homescreenDesign),
        for (final design in TaskbarDesign.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _DesignCard(
              design: design,
              selected: bar.enabled && design == bar.design,
              onTap: () => update((bar) => designDefaults(bar, design)),
            ),
          ),
        if (bar.enabled) ...[
          if (!player) ...[
            FieldTitle(t.homescreenPins),
            for (final (i, pin) in bar.pins.indexed)
              Row(
                children: [
                  IconView(design: pin.icon, size: 26),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      pin.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: luma.textPrimary),
                    ),
                  ),
                  _action(Icons.brush_rounded, t.homescreenEditIcon, () async {
                    final icon = await editIcon(context, repository, pin);
                    if (icon == null) return;
                    _pins((pins) => pins..[i] = pin.copyWith(icon: icon));
                  }),
                  _action(
                    Icons.arrow_upward_rounded,
                    t.homescreenMoveUp,
                    i == 0
                        ? null
                        : () => _pins(
                            (pins) => pins..insert(i - 1, pins.removeAt(i)),
                          ),
                  ),
                  _action(
                    Icons.close_rounded,
                    t.homescreenRemove,
                    () => _pins((pins) => pins..removeAt(i)),
                  ),
                ],
              ),
            const SizedBox(height: 6),
            addMenu((added) => _pins((pins) => pins..addAll(added))),
            SwitchField(
              label: t.homescreenShowOpenApps,
              value: bar.showRunning,
              onChanged: (on) => update((bar) => bar.copyWith(showRunning: on)),
            ),
            SwitchField(
              label: t.homescreenShowStart,
              value: bar.showStart,
              onChanged: (on) => update((bar) => bar.copyWith(showStart: on)),
            ),
          ],
          if (!bar.replacesWindows)
            SwitchField(
              label: t.homescreenAlwaysOnTop,
              hint: t.homescreenAlwaysOnTopHint,
              value: bar.onTop,
              onChanged: (on) => update((bar) => bar.copyWith(onTop: on)),
            ),
          SwitchField(
            label: t.homescreenAtTop,
            value: bar.atTop,
            onChanged: (on) => update((bar) => bar.copyWith(atTop: on)),
          ),
          SliderField(
            label: t.homescreenSize,
            value: bar.size,
            min: 32,
            max: 120,
            show: (value) => '${value.round()}',
            onChanged: (size) =>
                update((bar) => bar.copyWith(size: size), 'bar size'),
            onEnd: repository.endEdit,
          ),
          ColorField(
            label: t.homescreenBackground,
            value: bar.background,
            onChanged: (color) =>
                update((bar) => bar.copyWith(background: color)),
          ),
          SliderField(
            label: t.homescreenBackgroundOpacity,
            value: bar.opacity,
            min: 0,
            max: 1,
            onChanged: (opacity) =>
                update((bar) => bar.copyWith(opacity: opacity), 'bar opacity'),
            onEnd: repository.endEdit,
          ),
          ColorField(
            label: t.homescreenTextColor,
            value: bar.foreground,
            onChanged: (color) =>
                update((bar) => bar.copyWith(foreground: color)),
          ),
          ColorField(
            label: t.homescreenAccent,
            value: bar.accent,
            onChanged: (color) => update((bar) => bar.copyWith(accent: color)),
          ),
          if (loose)
            SliderField(
              label: t.homescreenRoundness,
              value: bar.radius,
              min: 0,
              max: 60,
              onChanged: (radius) =>
                  update((bar) => bar.copyWith(radius: radius), 'bar radius'),
              onEnd: repository.endEdit,
            ),
        ],
      ],
    );
  }

  Widget _action(IconData icon, String name, VoidCallback? onTap) => IconButton(
    tooltip: name,
    iconSize: 17,
    visualDensity: VisualDensity.compact,
    onPressed: onTap,
    icon: Icon(icon),
  );
}

/// A small picture of a design, drawn by the design itself.
class _DesignCard extends StatelessWidget {
  const _DesignCard({
    required this.design,
    required this.selected,
    required this.onTap,
  });

  final TaskbarDesign design;
  final bool selected;
  final VoidCallback onTap;

  static final _pins = [
    for (final (symbol, color) in const [
      ('globe', 0xFF1E90FF),
      ('folder', 0xFFF0A92B),
      ('music', 0xFFE93D82),
      ('mail', 0xFF46A758),
    ])
      HomeShortcut(
        name: symbol,
        target: symbol,
        icon: IconDesign.symbol(symbol, color: color),
      ),
  ];

  static const _live = HomeLive(
    volume: 0.5,
    media: MediaNow(
      title: 'Midnight Signal',
      artist: 'Lumen Park',
      position: Duration(seconds: 102),
      length: Duration(seconds: 248),
      tint: 0xFFB0406A,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final bar = designDefaults(
      TaskbarConfig(pins: _pins, showRunning: false),
      design,
    );
    final screen = Size(
      design == TaskbarDesign.player ? 1000 : 640,
      bar.size + 24,
    );
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: selected ? luma.accentSubtle : luma.surfaceHover,
            border: Border.all(
              color: selected ? luma.accent : luma.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                designName(L.of(context), design),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: luma.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              ExcludeSemantics(
                child: IgnorePointer(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: ColoredBox(
                      color: const Color(0xFF5E7FA6),
                      child: FittedBox(
                        child: SizedBox.fromSize(
                          size: screen,
                          child: TaskbarView(
                            bar: bar,
                            live: _live,
                            screen: screen,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
