import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/widgets/assistant_icons.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final glyph in AssistantGlyph.values) {
    test('${glyph.name} is a valid SVG', () async {
      final bytes = await SvgStringLoader(
        assistantIconSvg(glyph),
      ).loadBytes(null);
      expect(bytes.lengthInBytes, greaterThan(0));
    });
  }

  testWidgets('takes its size and colour from the IconTheme', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: IconTheme(
            data: IconThemeData(size: 19, color: Color(0xFFA9A3BD)),
            child: AssistantIcon(AssistantGlyph.projects),
          ),
        ),
      ),
    );
    expect(
      tester.getSize(find.byType(AssistantIcon)),
      const Size.square(19),
    );
    final picture = tester.widget<SvgPicture>(find.byType(SvgPicture));
    expect(
      picture.colorFilter,
      const ColorFilter.mode(Color(0xFFA9A3BD), BlendMode.srcIn),
    );
  });
}
