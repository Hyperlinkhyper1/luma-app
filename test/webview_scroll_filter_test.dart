import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/_shared/webview_scroll_filter.dart';

void main() {
  Future<List<Offset>> swipe(WidgetTester tester, List<Offset> moves) async {
    final seen = <Offset>[];
    await tester.pumpWidget(
      WebviewScrollFilter(
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerPanZoomUpdate: (event) => seen.add(event.panDelta),
          child: const SizedBox.expand(),
        ),
      ),
    );
    final gesture = await tester.createGesture(
      kind: PointerDeviceKind.trackpad,
    );
    await gesture.panZoomStart(const Offset(100, 100));
    var pan = Offset.zero;
    for (final move in moves) {
      pan += move;
      await gesture.panZoomUpdate(const Offset(100, 100), pan: pan);
    }
    await gesture.panZoomEnd();
    return seen;
  }

  double pagePixels(Iterable<double> deltas) =>
      deltas.fold(0.0, (sum, d) => sum + (d * 6).truncate() * 100 / 120);

  testWidgets('a vertical swipe that drifts sideways stays vertical', (
    tester,
  ) async {
    final seen = await swipe(tester, [
      for (var i = 0; i < 40; i++) Offset(i.isEven ? 0.8 : -0.4, -3),
    ]);
    expect(seen, isNotEmpty);
    expect(seen.every((d) => d.dx == 0), isTrue);
    expect(
      pagePixels(seen.map((d) => d.dy)),
      closeTo(-120 * SwipeAxisLock.speed, 1),
    );
  });

  testWidgets('a sideways swipe stays horizontal', (tester) async {
    final seen = await swipe(tester, [
      for (var i = 0; i < 20; i++) const Offset(5, 1),
    ]);
    expect(seen, isNotEmpty);
    expect(seen.every((d) => d.dy == 0), isTrue);
  });

  testWidgets('a swipe that turns from sideways to vertical follows', (
    tester,
  ) async {
    final seen = await swipe(tester, [
      for (var i = 0; i < 3; i++) const Offset(9, 0),
      for (var i = 0; i < 40; i++) const Offset(0, -10),
    ]);
    expect(seen.every((d) => d.dx == 0 || d.dy == 0), isTrue);
    expect(
      pagePixels(seen.map((d) => d.dy)),
      lessThan(-330 * SwipeAxisLock.speed),
    );
  });

  testWidgets('moves smaller than a wheel unit add up', (tester) async {
    final seen = await swipe(tester, [
      for (var i = 0; i < 200; i++) const Offset(0, 0.1),
    ]);
    expect(
      pagePixels(seen.map((d) => d.dy)),
      closeTo(20 * SwipeAxisLock.speed, 1),
    );
  });

  testWidgets('the wheel, clicks and hovering pass through', (tester) async {
    final seen = <Type>[];
    await tester.pumpWidget(
      WebviewScrollFilter(
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerPanZoomUpdate: (_) {},
          onPointerSignal: (_) => seen.add(PointerScrollEvent),
          onPointerDown: (e) {
            seen.add(PointerDownEvent);
            expect(e.localPosition, const Offset(50, 60));
          },
          onPointerHover: (_) => seen.add(PointerHoverEvent),
          child: const SizedBox.expand(),
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(const Offset(50, 60));
    await mouse.down(const Offset(50, 60));
    await mouse.up();
    await tester.sendEventToBinding(
      const PointerScrollEvent(
        position: Offset(50, 60),
        scrollDelta: Offset(0, 100),
      ),
    );
    await mouse.removePointer();
    expect(
      seen,
      containsAll([PointerHoverEvent, PointerDownEvent, PointerScrollEvent]),
    );
  });
}
