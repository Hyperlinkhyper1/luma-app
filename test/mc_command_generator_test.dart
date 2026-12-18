import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/game_tools/minecraft/mc_tool_catalog.dart';
import 'package:luma/features/plugins/installed/game_tools/minecraft/mc_tool_host.dart';
import 'package:luma/features/plugins/installed/game_tools/minecraft/tools/admins/command_generator_tool.dart';
import 'package:luma/features/plugins/installed/game_tools/minecraft/ui/mc_style.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

Widget _app(Widget child) => MaterialApp(
  theme: LumaTheme.light,
  localizationsDelegates: L.localizationsDelegates,
  supportedLocales: L.supportedLocales,
  home: Scaffold(body: child),
);

Future<void> _openTool(WidgetTester tester, {double width = 1400}) async {
  tester.view.physicalSize = Size(width, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(
      CommandGeneratorTool(
        host: McToolHost(tool: McTool.commandGenerator, onBack: () {}),
      ),
    ),
  );
  await tester.pump();
}

String _command(WidgetTester tester) =>
    tester.widget<McCodeBox>(find.byType(McCodeBox)).code;

Finder _stepperField(int index) => find.descendant(
  of: find.byType(McStepper).at(index),
  matching: find.byType(TextField),
);

void main() {
  testWidgets('an enchantment level can be typed', (tester) async {
    await _openTool(tester);
    await tester.enterText(_stepperField(1), '42');
    await tester.pump();
    expect(_command(tester), contains('enchantments={sharpness:42}'));

    await tester.enterText(_stepperField(1), '999');
    await tester.pump();
    expect(_command(tester), contains('sharpness:255'));
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pump();
    expect(find.text('255'), findsOneWidget);

    await tester.enterText(_stepperField(1), '');
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pump();
    expect(find.text('255'), findsOneWidget);
  });

  testWidgets('clicking the number selects it and the buttons still step', (
    tester,
  ) async {
    await _openTool(tester);
    await tester.tap(_stepperField(1));
    await tester.pump();
    final controller = tester.widget<TextField>(_stepperField(1)).controller!;
    expect(controller.selection.textInside(controller.text), '5');

    await tester.enterText(_stepperField(1), '7');
    await tester.tap(
      find.descendant(
        of: find.byType(McStepper).at(1),
        matching: find.byIcon(Icons.add_rounded),
      ),
    );
    await tester.pump();
    expect(_command(tester), contains('sharpness:8'));
    expect(controller.text, '8');
  });

  testWidgets('a stepper that is not live waits for the number to be done', (
    tester,
  ) async {
    final reported = <int>[];
    await tester.pumpWidget(
      _app(McStepper(value: 5, live: false, onChanged: reported.add)),
    );
    await tester.enterText(find.byType(TextField), '12');
    expect(reported, isEmpty);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(reported, [12]);
  });

  testWidgets('an attribute modifier fits on a phone', (tester) async {
    await _openTool(tester, width: 390);
    final add = find.text('Add attribute modifier');
    await tester.ensureVisible(add);
    await tester.pump();
    await tester.tap(add);
    await tester.pump();
    expect(find.text('Attack Damage'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('attribute modifiers end up in the give command', (tester) async {
    await _openTool(tester);
    expect(_command(tester), isNot(contains('attribute_modifiers')));

    await tester.tap(find.text('Add attribute modifier'));
    await tester.pump();
    final amount = find.widgetWithText(McTextField, '1');
    await tester.enterText(amount, '-2,5');
    await tester.pump();
    expect(
      _command(tester),
      contains(
        'attribute_modifiers=[{type:"attack_damage",id:"luma:mainhand_1",'
        'amount:-2.5,operation:"add_value",slot:"mainhand"}]',
      ),
    );

    await tester.enterText(find.widgetWithText(McTextField, '-2,5'), '');
    await tester.pump();
    expect(_command(tester), isNot(contains('attribute_modifiers')));
    expect(tester.takeException(), isNull);
  });
}
