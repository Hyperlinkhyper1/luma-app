import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/benchmark_proxy.dart';
import 'package:test/test.dart';

void main() {
  group('BenchmarkProxy.parse', () {
    test('empty means direct', () {
      expect(BenchmarkProxy.parse(null), isNull);
      expect(BenchmarkProxy.parse('  '), isNull);
    });

    test('reads the gluetun address', () {
      final p = BenchmarkProxy.parse('http://gluetun:8888')!;
      expect(p.host, 'gluetun');
      expect(p.port, 8888);
      expect(p.findProxyValue, 'PROXY gluetun:8888');
      expect(p.display, 'http://gluetun:8888');
    });

    test('carries credentials but keeps them out of the display', () {
      final p = BenchmarkProxy.parse('http://bench:s%2Fecret@10.0.0.5:3128/')!;
      expect(p.username, 'bench');
      expect(p.password, 's/ecret');
      expect(p.findProxyValue, 'PROXY bench:s/ecret@10.0.0.5:3128');
      expect(p.display, 'http://10.0.0.5:3128');
    });

    for (final bad in [
      'gluetun:8888',
      'https://gluetun:8888',
      'socks5://gluetun:1080',
      'http://gluetun',
      'http://gluetun:8888/path',
      'http://user@gluetun:8888',
      'http://user:p%40ss@gluetun:8888',
      'http://user:p%3Bss@gluetun:8888',
    ]) {
      test('refuses $bad', () {
        expect(() => BenchmarkProxy.parse(bad), throwsFormatException);
      });
    }
  });

  test('every request goes to the proxy, with its credentials', () async {
    final proxy = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => proxy.close(force: true));
    final seen = <(String, String?)>[];
    proxy.listen((req) {
      seen.add((
        req.uri.toString(),
        req.headers.value(HttpHeaders.proxyAuthorizationHeader)
      ));
      req.response
        ..write('via proxy')
        ..close();
    });

    final client = BenchmarkProxy.parse(
            'http://bench:secret@127.0.0.1:${proxy.port}')!
        .client();
    addTearDown(() => client.close(force: true));
    final res = await (await client
            .getUrl(Uri.parse('http://provider.invalid/v1/models')))
        .close();
    expect(await res.transform(utf8.decoder).join(), 'via proxy');
    expect(seen, [
      (
        'http://provider.invalid/v1/models',
        'Basic ${base64Encode(utf8.encode('bench:secret'))}'
      )
    ]);
  });

  test('HTTPS opens a CONNECT tunnel at the proxy', () async {
    final proxy = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => proxy.close(force: true));
    final seen = <(String, String, String?)>[];
    proxy.listen((req) {
      seen.add((
        req.method,
        req.uri.toString(),
        req.headers.value(HttpHeaders.proxyAuthorizationHeader)
      ));
      req.response
        ..statusCode = HttpStatus.badGateway
        ..close();
    });

    final client = BenchmarkProxy.parse(
            'http://bench:secret@127.0.0.1:${proxy.port}')!
        .client();
    addTearDown(() => client.close(force: true));
    await expectLater(
        client.postUrl(Uri.parse('https://openrouter.ai/api/v1/chat')),
        throwsA(anything));
    expect(seen, [
      (
        'CONNECT',
        'openrouter.ai:443',
        'Basic ${base64Encode(utf8.encode('bench:secret'))}'
      )
    ]);
  });
}
