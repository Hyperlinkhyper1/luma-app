import 'dart:io';

/// LUMA_BENCHMARK_PROXY: a plain HTTP proxy that the Add benchmark and
/// Repair runs reach their AI provider through, so that they leave from
/// another country than the server. Some models refuse requests from the
/// EU; behind the compose file's gluetun service (Proton VPN, US exit) the
/// value is `http://gluetun:8888`. Everything else the server does keeps
/// using the host's own connection.
///
/// HTTPS still runs end to end: the proxy only sees a CONNECT to the
/// provider's host, never the key or the prompt.
class BenchmarkProxy {
  const BenchmarkProxy._(this.host, this.port, this.username, this.password);

  final String host;
  final int port;
  final String? username;
  final String? password;

  /// `http://[user:pass@]host:port`, or null for an empty value. Throws a
  /// [FormatException] for anything else, including credentials that
  /// [HttpClient.findProxy]'s `PROXY user:pass@host:port` form can't carry.
  static BenchmarkProxy? parse(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    if (uri == null || uri.scheme != 'http' || uri.host.isEmpty) {
      throw const FormatException(
          'expected http://[user:pass@]host:port, e.g. http://gluetun:8888');
    }
    if (!uri.hasPort) {
      throw const FormatException('the port is missing (gluetun uses 8888)');
    }
    if ((uri.path.isNotEmpty && uri.path != '/') ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException('only a host and port, no path');
    }
    String? user;
    String? pass;
    if (uri.userInfo.isNotEmpty) {
      final colon = uri.userInfo.indexOf(':');
      if (colon <= 0 || colon == uri.userInfo.length - 1) {
        throw const FormatException('credentials must be user:password');
      }
      user = Uri.decodeComponent(uri.userInfo.substring(0, colon));
      pass = Uri.decodeComponent(uri.userInfo.substring(colon + 1));
      final unsafe = RegExp(r'[@;\s]');
      if (user.contains(':') || unsafe.hasMatch(user) || unsafe.hasMatch(pass)) {
        throw const FormatException(
            'the user may not contain ":", and neither part "@", ";" or '
            'spaces');
      }
    }
    return BenchmarkProxy._(uri.host, uri.port, user, pass);
  }

  /// Where the requests go, without the credentials, for logs.
  String get display => 'http://$host:$port';

  /// The value [HttpClient.findProxy] returns for every request.
  String get findProxyValue => username == null
      ? 'PROXY $host:$port'
      : 'PROXY $username:$password@$host:$port';

  /// A client whose every request goes through this proxy.
  HttpClient client() => HttpClient()..findProxy = (_) => findProxyValue;
}
