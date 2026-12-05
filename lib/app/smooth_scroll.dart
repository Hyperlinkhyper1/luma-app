import 'package:flutter/widgets.dart';

/// A [ScrollController] whose mouse-wheel ticks glide to their target instead
/// of jumping there. Ticks that arrive while a glide is running add onto its
/// target, so spinning the wheel quickly keeps one continuous motion. Drags,
/// flings and trackpad pans behave exactly as with a plain controller.
class SmoothScrollController extends ScrollController {
  SmoothScrollController({
    super.initialScrollOffset,
    super.keepScrollOffset,
    super.debugLabel,
    this.duration = const Duration(milliseconds: 240),
    this.curve = Curves.easeOutCubic,
  });

  final Duration duration;
  final Curve curve;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    return _SmoothWheelScrollPosition(
      physics: physics,
      context: context,
      initialPixels: initialScrollOffset,
      keepScrollOffset: keepScrollOffset,
      oldPosition: oldPosition,
      debugLabel: debugLabel,
      duration: duration,
      curve: curve,
    );
  }
}

class _SmoothWheelScrollPosition extends ScrollPositionWithSingleContext {
  _SmoothWheelScrollPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
    required this.duration,
    required this.curve,
  });

  final Duration duration;
  final Curve curve;
  double? _target;

  @override
  void pointerScroll(double delta) {
    if (delta == 0.0) {
      goBallistic(0.0);
      return;
    }
    final base = _target ?? pixels;
    final target = (base + delta).clamp(minScrollExtent, maxScrollExtent);
    if (target == base) return;
    _target = target;
    animateTo(target, duration: duration, curve: curve).whenComplete(() {
      if (_target == target) _target = null;
    });
  }
}
