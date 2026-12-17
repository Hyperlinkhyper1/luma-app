import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Makes touchpad scrolling work in a `webview_windows` page.
///
/// That plugin turns every touchpad move into a horizontal and a vertical
/// wheel event. WebView2 merges the two, and a page then receives the
/// vertical part as horizontal scrolling, so a swipe that drifts sideways by
/// a single pixel did not scroll at all. This sits around the plugin's
/// widget and rewrites the moves on their way in, so each swipe only ever
/// goes one way.
class WebviewScrollFilter extends SingleChildRenderObjectWidget {
  const WebviewScrollFilter({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderWebviewScrollFilter();
}

/// Turns the moves of one touchpad swipe into moves along a single axis: the
/// one the swipe mostly follows over its first few pixels, until the fingers
/// clearly turn the other way.
class SwipeAxisLock {
  /// How far a swipe goes before its axis is settled. Nothing is lost: what
  /// was held back is part of the first move let through.
  static const slop = 3.0;

  /// How far the latest moves must go across the axis, and at least twice as
  /// far as along it, before the swipe changes axis.
  static const turn = 8.0;
  static const _recentDecay = 0.8;

  /// Page pixels per pixel of swipe. Above 1 because the page gets no
  /// momentum after the fingers lift.
  static const speed = 2.0;

  /// The plugin multiplies a delta by this and drops the fraction, giving
  /// wheel units of [_pixelsPerUnit] page pixels.
  static const _unitsPerDelta = 6;
  static const _pixelsPerUnit = 100 / 120;

  Axis? _axis;
  Offset _held = Offset.zero;
  Offset _recent = Offset.zero;
  double _fraction = 0;

  void reset() {
    _axis = null;
    _held = Offset.zero;
    _recent = Offset.zero;
    _fraction = 0;
  }

  /// The delta to hand the plugin for a move of [delta].
  Offset move(Offset delta) {
    _recent = _recent * _recentDecay + delta;
    if (_axis == null) {
      _held += delta;
      if (_held.distance < slop) return Offset.zero;
      _axis = _held.dx.abs() > _held.dy.abs() ? Axis.horizontal : Axis.vertical;
      delta = _held;
    } else {
      final sideways = _axis == Axis.horizontal;
      final across = (sideways ? _recent.dy : _recent.dx).abs();
      final along = (sideways ? _recent.dx : _recent.dy).abs();
      if (across > turn && across > along * 2) {
        _axis = flipAxis(_axis!);
        _fraction = 0;
      }
    }
    final along = _axis == Axis.horizontal ? delta.dx : delta.dy;
    final units = along * speed / _pixelsPerUnit + _fraction;
    final whole = units.truncate();
    _fraction = units - whole;
    if (whole == 0) return Offset.zero;
    final out = (whole + whole.sign * 0.01) / _unitsPerDelta;
    return _axis == Axis.horizontal ? Offset(out, 0) : Offset(0, out);
  }
}

class _RenderWebviewScrollFilter extends RenderProxyBox {
  final _swipe = SwipeAxisLock();

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      super.hitTest(_FilteredHitTestResult(result, _swipe), position: position);
}

/// Puts a [_FilteredListener] in the path in place of the plugin's listener.
/// Everything else goes in as it is, mouse regions included, so cursors keep
/// working.
class _FilteredHitTestResult extends BoxHitTestResult {
  _FilteredHitTestResult(super.result, this._swipe) : super.wrap();

  final SwipeAxisLock _swipe;

  @override
  void add(HitTestEntry entry) {
    final target = entry.target;
    super.add(
      target is RenderPointerListener && target.onPointerPanZoomUpdate != null
          ? HitTestEntry(_FilteredListener(target, _swipe))
          : entry,
    );
  }
}

class _FilteredListener implements HitTestTarget {
  _FilteredListener(this._listener, this._swipe);

  final RenderPointerListener _listener;
  final SwipeAxisLock _swipe;

  @override
  void handleEvent(PointerEvent event, HitTestEntry entry) {
    if (event is PointerPanZoomStartEvent) _swipe.reset();
    if (event is PointerPanZoomUpdateEvent) {
      final delta = _swipe.move(event.panDelta);
      if (delta == Offset.zero) return;
      _listener.onPointerPanZoomUpdate?.call(
        PointerPanZoomUpdateEvent(
          viewId: event.viewId,
          timeStamp: event.timeStamp,
          device: event.device,
          pointer: event.pointer,
          position: event.position,
          embedderId: event.embedderId,
          pan: event.pan,
          panDelta: delta,
          scale: event.scale,
          rotation: event.rotation,
        ),
      );
      return;
    }
    _listener.handleEvent(
      event,
      BoxHitTestEntry(_listener, event.localPosition),
    );
  }
}
