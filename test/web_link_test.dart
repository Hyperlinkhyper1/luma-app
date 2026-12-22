import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/web_link.dart';

void main() {
  test('web links are kept', () {
    expect(webLinkOf('https://modrinth.com/mod/x')?.host, 'modrinth.com');
    expect(webLinkOf(' HTTP://example.com/a?b=c ')?.host, 'example.com');
  });

  test('links that could start a program or another app are refused', () {
    for (final link in [
      'file:///C:/folder/program.exe',
      'file://host.example/share/setup.exe',
      r'\\host.example\share\setup.exe',
      r'C:\folder\program.exe',
      'search-ms:query=x',
      'steam://run/1',
      'javascript:void(0)',
      'https:',
      '/relative',
      '',
      null,
    ]) {
      expect(webLinkOf(link), isNull, reason: '$link');
    }
  });

  test('a refused link is never handed to the system', () async {
    expect(await openWebLink('file:///C:/folder/program.exe'), isFalse);
  });
}
