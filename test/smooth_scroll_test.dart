import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/smooth_scroll.dart';

void main() {
  Future<SmoothScrollController> pump(WidgetTester tester) async {
    final controller = SmoothScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          height: 300,
          child: ListView.builder(
            controller: controller,
            itemCount: 100,
            itemBuilder: (_, i) => SizedBox(height: 50, child: Text('$i')),
          ),
        ),
      ),
    );
    return controller;
  }

  Future<void> wheel(WidgetTester tester, double dy) async {
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(const Offset(50, 50)));
    await tester.sendEventToBinding(pointer.scroll(Offset(0, dy)));
  }

  testWidgets('a wheel tick glides instead of jumping', (tester) async {
    final controller = await pump(tester);
    await wheel(tester, 100);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(controller.offset, greaterThan(0));
    expect(controller.offset, lessThan(100));
    await tester.pumpAndSettle();
    expect(controller.offset, 100);
  });

  testWidgets('ticks during a glide add onto its target', (tester) async {
    final controller = await pump(tester);
    await wheel(tester, 100);
    await tester.pump(const Duration(milliseconds: 40));
    await wheel(tester, 100);
    await tester.pumpAndSettle();
    expect(controller.offset, 200);
  });

  testWidgets('the target stops at the end of the list', (tester) async {
    final controller = await pump(tester);
    final max = controller.position.maxScrollExtent;
    controller.jumpTo(max - 30);
    await tester.pump();
    await wheel(tester, 100);
    await tester.pumpAndSettle();
    expect(controller.offset, max);
  });
}
