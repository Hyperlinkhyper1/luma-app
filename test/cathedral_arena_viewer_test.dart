import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/cathedral_test_page.dart';

void main() {
  test('the arena viewer offers an inside view and moves in by itself', () {
    final html = cathedralArenaViewerHtml('AAAA', (
      outside: 'Outside',
      inside: 'Inside',
    ));
    expect(html, contains('<button id="outside"'));
    expect(html, contains('<button id="inside"'));
    expect(html, contains("mode='inside'"));
    expect(html, contains('atob("AAAA")'));
  });

  test('the arena viewer escapes its labels', () {
    final html = cathedralArenaViewerHtml('', (
      outside: '<b>Out</b>',
      inside: 'In & about',
    ));
    expect(html, isNot(contains('<b>Out</b>')));
    expect(html, contains('&lt;b&gt;Out&lt;&#47;b&gt;'));
    expect(html, contains('In &amp; about'));
  });
}
