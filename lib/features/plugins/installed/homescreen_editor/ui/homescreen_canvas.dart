import 'dart:io';
import 'dart:math' as math;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../theme/luma_theme.dart';
import '../desktop/homescreen_feed.dart';
import '../homescreen_live.dart';
import '../homescreen_models.dart';
import '../homescreen_repository.dart';
import '../logic/snapping.dart';
import '../view/homescreen_view.dart';
import '../view/taskbar_view.dart';

/// The desktop at a smaller size, to put things in their place on.
class HomescreenCanvas extends StatefulWidget {
  const HomescreenCanvas({
    super.key,
    required this.repository,
    required this.feed,
    required this.screen,
    required this.selected,
    required this.onSelect,
    required this.onTaskbar,
    required this.onDrop,
  });

  final HomescreenRepository repository;
  final HomescreenFeed feed;
  final Size screen;
  final String? selected;
  final ValueChanged<String?> onSelect;
  final VoidCallback onTaskbar;

  /// Files from Explorer, with where they were dropped.
  final void Function(List<String> paths, Offset place) onDrop;

  @override
  State<HomescreenCanvas> createState() => _HomescreenCanvasState();
}

class _HomescreenCanvasState extends State<HomescreenCanvas> {
  final _focus = FocusNode(debugLabel: 'homescreen canvas');
  final _screenKey = GlobalKey();
  late final String? _wallpaper = widget.repository.native?.wallpaper();
  double? _guideX;
  double? _guideY;
  Rect? _dragged;
  bool _dropping = false;

  HomescreenRepository get _repository => widget.repository;
  HomeItem? get _item => _repository.layout.item(widget.selected);

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _drag(HomeItem item, Offset delta) {
    // Counted from where the pointer is, so a snapped item can be pulled free.
    final free = (_dragged ?? item.rect).shift(delta);
    _dragged = free;
    final snap = snapMove(
      free,
      _repository.layout.items
          .where((other) => other.id != item.id)
          .map((other) => other.rect),
      widget.screen,
    );
    setState(() {
      _guideX = snap.guideX;
      _guideY = snap.guideY;
    });
    _repository.updateItem(
      item.id,
      (item) => item.copyWith(rect: snap.offset & item.rect.size),
      merge: 'move ${item.id}',
    );
  }

  void _resize(HomeItem item, Offset delta) {
    final now = _dragged ?? item.rect;
    var width = now.width + delta.dx;
    var height = now.height + delta.dy;
    if (item.shortcut != null) {
      width = height = now.width + (delta.dx + delta.dy) / 2;
    }
    final free = Rect.fromLTWH(now.left, now.top, width, height);
    _dragged = free;
    final least = item.shortcut != null ? 24.0 : 60.0;
    double fit(double length, double room) =>
        ((length / 5).round() * 5.0).clamp(least, math.max(least, room));
    final roomX = widget.screen.width - now.left;
    final roomY = widget.screen.height - now.top;
    final size = item.shortcut != null
        ? Size.square(fit(free.width, math.min(roomX, roomY)))
        : Size(fit(free.width, roomX), fit(free.height, roomY));
    _repository.updateItem(
      item.id,
      (item) => item.copyWith(rect: item.rect.topLeft & size),
      merge: 'resize ${item.id}',
    );
  }

  void _endDrag() {
    _dragged = null;
    _repository.endEdit();
    setState(() => _guideX = _guideY = null);
  }

  void _nudge(double x, double y) {
    final item = _item;
    if (item == null) return;
    final step = HardwareKeyboard.instance.isShiftPressed ? 10.0 : 1.0;
    _repository.updateItem(
      item.id,
      (item) => item.copyWith(
        rect: fitOnScreen(item.rect.shift(Offset(x, y) * step), widget.screen),
      ),
      merge: 'nudge ${item.id}',
    );
  }

  void _delete() {
    final item = _item;
    if (item == null) return;
    widget.onSelect(null);
    _repository.edit(
      (layout) => layout.copyWith(
        items: [
          for (final other in layout.items)
            if (other.id != item.id) other,
        ],
      ),
    );
  }

  void _duplicate() {
    final item = _item;
    if (item == null) return;
    final copy = item.copyWith(
      id: HomescreenRepository.newId(),
      rect: fitOnScreen(item.rect.shift(const Offset(20, 20)), widget.screen),
    );
    _repository.edit(
      (layout) => layout.copyWith(items: [...layout.items, copy]),
    );
    widget.onSelect(copy.id);
  }

  Map<ShortcutActivator, VoidCallback> get _keys => {
    for (final shift in [false, true]) ...{
      SingleActivator(LogicalKeyboardKey.arrowLeft, shift: shift): () =>
          _nudge(-1, 0),
      SingleActivator(LogicalKeyboardKey.arrowRight, shift: shift): () =>
          _nudge(1, 0),
      SingleActivator(LogicalKeyboardKey.arrowUp, shift: shift): () =>
          _nudge(0, -1),
      SingleActivator(LogicalKeyboardKey.arrowDown, shift: shift): () =>
          _nudge(0, 1),
    },
    const SingleActivator(LogicalKeyboardKey.delete): _delete,
    const SingleActivator(LogicalKeyboardKey.escape): () =>
        widget.onSelect(null),
    const SingleActivator(LogicalKeyboardKey.keyD, control: true): _duplicate,
    const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
        _repository.undo,
    const SingleActivator(LogicalKeyboardKey.keyY, control: true):
        _repository.redo,
  };

  void _drop(DropDoneDetails details) {
    setState(() => _dropping = false);
    final box = _screenKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    widget.onDrop([
      for (final file in details.files)
        if (file.path.isNotEmpty) file.path,
    ], box.globalToLocal(details.globalPosition));
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final screen = widget.screen;
    return CallbackShortcuts(
      bindings: _keys,
      child: Focus(
        focusNode: _focus,
        child: DropTarget(
          onDragEntered: (_) => setState(() => _dropping = true),
          onDragExited: (_) => setState(() => _dropping = false),
          onDragDone: _drop,
          child: Center(
            child: AspectRatio(
              aspectRatio: screen.aspectRatio,
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                ),
                foregroundDecoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _dropping ? luma.accent : luma.border,
                    width: _dropping ? 3 : 1,
                  ),
                ),
                child: LayoutBuilder(
                  builder: (context, box) => FittedBox(
                    child: SizedBox.fromSize(
                      key: _screenKey,
                      size: screen,
                      child: ListenableBuilder(
                        listenable: Listenable.merge([
                          _repository,
                          widget.feed,
                        ]),
                        builder: (context, _) =>
                            _screen(context, screen.width / box.maxWidth),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// [pixel] is how many screen pixels one pixel of the editor stands for, so
  /// handles keep their size.
  Widget _screen(BuildContext context, double pixel) {
    final layout = _repository.layout;
    final live = widget.feed.value;
    final accent = context.luma.accent;
    final bar = layout.taskbar;
    final selected = _item;
    final covered = _repository.native?.taskbar() ?? kNothingCovered;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: () {
              _focus.requestFocus();
              widget.onSelect(null);
            },
            child: _Wallpaper(path: _wallpaper),
          ),
        ),
        for (final item in layout.items) _placed(item, live),
        if (bar.enabled) ...[
          Positioned.fill(
            child: IgnorePointer(
              child: TaskbarView(
                bar: bar,
                live: live,
                screen: widget.screen,
                covered: covered,
              ),
            ),
          ),
          for (final part in TaskbarMetrics(
            bar,
            live,
            widget.screen,
            covered: covered,
          ).parts)
            Positioned.fromRect(
              rect: part,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onTaskbar,
                ),
              ),
            ),
        ],
        // Where the Windows taskbar is, so nothing ends up behind it.
        for (final (height, atTop) in [
          (covered.top, true),
          (covered.bottom, false),
        ])
          if (height > 0)
            Positioned(
              left: 0,
              right: 0,
              top: atTop ? 0 : null,
              bottom: atTop ? null : 0,
              height: height,
              child: const IgnorePointer(
                child: ColoredBox(color: Color(0xCC202024)),
              ),
            ),
        if (_guideX case final x?)
          Positioned(
            left: x - pixel / 2,
            top: 0,
            bottom: 0,
            width: pixel,
            child: ColoredBox(color: accent),
          ),
        if (_guideY case final y?)
          Positioned(
            top: y - pixel / 2,
            left: 0,
            right: 0,
            height: pixel,
            child: ColoredBox(color: accent),
          ),
        if (selected != null) ..._frame(selected, accent, pixel),
      ],
    );
  }

  Widget _placed(HomeItem item, HomeLive live) => Positioned.fromRect(
    key: ValueKey(item.id),
    rect: item.bounds,
    child: MouseRegion(
      cursor: SystemMouseCursors.move,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _focus.requestFocus();
          widget.onSelect(item.id);
        },
        onPanStart: (_) {
          _focus.requestFocus();
          _repository.endEdit();
          widget.onSelect(item.id);
        },
        onPanUpdate: (details) {
          final now = _repository.layout.item(item.id);
          if (now != null) _drag(now, details.delta);
        },
        onPanEnd: (_) => _endDrag(),
        onPanCancel: _endDrag,
        child: IgnorePointer(
          child: HomeItemView(item: item, live: live),
        ),
      ),
    ),
  );

  List<Widget> _frame(HomeItem item, Color accent, double pixel) {
    final handle = 16 * pixel;
    return [
      Positioned.fromRect(
        rect: item.rect.inflate(3 * pixel),
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(
                item.cornerRadius + 3 * pixel,
              ),
              border: Border.all(color: accent, width: 2 * pixel),
            ),
          ),
        ),
      ),
      Positioned(
        left: item.rect.right - handle / 2,
        top: item.rect.bottom - handle / 2,
        width: handle,
        height: handle,
        child: MouseRegion(
          cursor: SystemMouseCursors.resizeUpLeftDownRight,
          child: GestureDetector(
            onPanStart: (_) => _repository.endEdit(),
            onPanUpdate: (details) {
              final now = _item;
              if (now != null) _resize(now, details.delta);
            },
            onPanEnd: (_) => _endDrag(),
            onPanCancel: _endDrag,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: accent, width: 3 * pixel),
              ),
            ),
          ),
        ),
      ),
    ];
  }
}

class _Wallpaper extends StatelessWidget {
  const _Wallpaper({required this.path});

  final String? path;

  static const _plain = DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF173A63), Color(0xFF7D7F9B), Color(0xFFE9A88D)],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => path == null
      ? _plain
      : Image.file(
          File(path!),
          fit: BoxFit.cover,
          cacheWidth: 1600,
          errorBuilder: (_, _, _) => _plain,
        );
}
