import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'launcher_kit.dart';

/// Which section is open, and where each page is while they slide past each
/// other. The sections lie under one another in the order of the enum, so a
/// later one comes up from the bottom and an earlier one down from the top.
class SectionSlide {
  SectionSlide({required TickerProvider vsync})
    : _controller = AnimationController(
        vsync: vsync,
        duration: duration,
        value: 1,
      );

  static const duration = Duration(milliseconds: 420);

  final section = ValueNotifier(LauncherSection.home);
  final AnimationController _controller;
  Map<LauncherSection, double> _start = {LauncherSection.home: 0};

  /// Hears every frame of a slide.
  Listenable get motion => _controller;

  bool get moving => _controller.value < 1;

  /// How far [page] is from its place, in page heights: 0 is in view, 1 just
  /// below it and -1 just above. Null when none of it shows.
  double? offsetOf(LauncherSection page) {
    final start = _start[page];
    if (start == null) return null;
    final travelled = Curves.easeOutCubic.transform(_controller.value);
    final offset = start - _start[section.value]! * travelled;
    return page == section.value || offset.abs() < 0.9999 ? offset : null;
  }

  /// Slides to [target]. A slide that was still going carries on from where
  /// its pages are.
  void go(LauncherSection target, {bool animate = true}) {
    final from = section.value;
    if (target == from) return;
    final start = {for (final page in _start.keys) page: ?offsetOf(page)};
    start.putIfAbsent(
      target,
      () => target.index > from.index
          ? start.values.reduce(math.max) + 1
          : start.values.reduce(math.min) - 1,
    );
    _start = start;
    section.value = target;
    if (animate) {
      _controller.forward(from: 0);
    } else {
      _controller.value = 1;
    }
  }

  void dispose() {
    section.dispose();
    _controller.dispose();
  }
}

/// The page of each section, built the first time it is opened and then
/// kept, so switching back does not lose a search or a scroll.
class SectionSlideView extends StatefulWidget {
  const SectionSlideView({
    super.key,
    required this.slide,
    required this.pageBuilder,
  });

  final SectionSlide slide;
  final Widget Function(BuildContext context, LauncherSection section)
  pageBuilder;

  @override
  State<SectionSlideView> createState() => _SectionSlideViewState();
}

class _SectionSlideViewState extends State<SectionSlideView> {
  final _pages = <LauncherSection, Widget>{};

  Widget _place(LauncherSection section) {
    final offset = widget.slide.offsetOf(section);
    return Offstage(
      key: ValueKey(section),
      offstage: offset == null,
      child: TickerMode(
        enabled: offset != null,
        child: ExcludeFocus(
          excluding: section != widget.slide.section.value,
          child: FractionalTranslation(
            translation: Offset(0, offset ?? 0),
            child: RepaintBoundary(child: _pages[section]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.slide.section, widget.slide.motion]),
    builder: (context, _) {
      final current = widget.slide.section.value;
      _pages[current] ??= widget.pageBuilder(context, current);
      return IgnorePointer(
        ignoring: widget.slide.moving,
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              for (final section in LauncherSection.values)
                if (_pages.containsKey(section)) _place(section),
            ],
          ),
        ),
      );
    },
  );
}

/// Turns scrolling that nothing inside [child] has a use for into steps: 1
/// for down, -1 for up.
///
/// A list under the pointer always goes first. Reaching its end does not
/// step by itself: that takes a short rest and then another scroll. One spin
/// of the wheel, or one swipe on a touchpad, is one step.
class ScrollSteps extends StatefulWidget {
  const ScrollSteps({super.key, required this.onStep, required this.child});

  final ValueChanged<int> onStep;
  final Widget child;

  @override
  State<ScrollSteps> createState() => _ScrollStepsState();
}

class _ScrollStepsState extends State<ScrollSteps> {
  static const _restAfterList = Duration(milliseconds: 400);
  static const _restAfterStep = Duration(milliseconds: 160);
  static const _wheelDistance = 20.0;
  static const _swipeDistance = 60.0;

  Duration? _listScrolledAt;
  Duration? _steppedAt;
  Duration? _wheelAt;
  double _wheel = 0;

  double _swipe = 0;
  bool _swiping = false;
  bool _swipeUsed = false;

  static bool _within(Duration? earlier, Duration now, Duration rest) =>
      earlier != null && now - earlier < rest;

  void _onSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isShiftPressed) return;
    final delta = event.scrollDelta;
    if (delta.dy == 0 || delta.dx.abs() > delta.dy.abs()) return;

    // Only the first to register is called, and a list inside comes before
    // this. So the event counts as the list's until it is handed to us.
    final before = _listScrolledAt;
    _listScrolledAt = event.timeStamp;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      _listScrolledAt = before;
      _onSpareWheel(event.timeStamp, delta.dy);
    });
  }

  void _onSpareWheel(Duration now, double delta) {
    if (_within(_listScrolledAt, now, _restAfterList)) {
      _listScrolledAt = now;
      return;
    }
    if (_within(_steppedAt, now, _restAfterStep)) {
      _steppedAt = now;
      return;
    }
    if (!_within(_wheelAt, now, _restAfterList) || _wheel.sign != delta.sign) {
      _wheel = 0;
    }
    _wheelAt = now;
    _wheel += delta;
    if (_wheel.abs() < _wheelDistance) return;
    _wheel = 0;
    _steppedAt = now;
    widget.onStep(delta > 0 ? 1 : -1);
  }

  void _onSwipeStart(PointerPanZoomStartEvent event) {
    _swipe = 0;
    _swiping = true;
    _swipeUsed = false;
  }

  void _onSwipe(PointerPanZoomUpdateEvent event) {
    if (_swipeUsed) return;
    // Looks at the distance before this event, so that a list which picks
    // the swipe up has had the chance to move first.
    if (_swipe.abs() >= _swipeDistance) {
      _swipeUsed = true;
      if (event.pan.dy.abs() > event.pan.dx.abs()) {
        widget.onStep(_swipe < 0 ? 1 : -1);
      }
      return;
    }
    _swipe += event.panDelta.dy;
  }

  bool _onListScrolled(ScrollUpdateNotification notification) {
    if (_swiping) _swipeUsed = true;
    return false;
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerSignal: _onSignal,
    onPointerPanZoomStart: _onSwipeStart,
    onPointerPanZoomUpdate: _onSwipe,
    onPointerPanZoomEnd: (_) => _swiping = false,
    child: NotificationListener<ScrollUpdateNotification>(
      onNotification: _onListScrolled,
      child: widget.child,
    ),
  );
}
