import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../password_repository.dart';

/// One known breach an address turned up in.
class BreachHit {
  const BreachHit({
    required this.title,
    required this.domain,
    required this.date,
    required this.records,
    required this.exposed,
  });

  final String title;
  final String domain;

  /// As the source gives it: a full date, or only a year.
  final String date;
  final int? records;

  /// The kinds of data that leaked, in the source's own words.
  final List<String> exposed;
}

enum BreachLookupProblem { invalidKey, rateLimited, unavailable }

class BreachLookupException implements Exception {
  const BreachLookupException(this.problem);
  final BreachLookupProblem problem;
  @override
  String toString() => 'BreachLookupException: ${problem.name}';
}

/// Looks things up in the public lists of leaked data. Each request goes
/// straight from this device to the service, only when the user asks.
///
/// Have I Been Pwned only answers for an address with a paid key, so without
/// one the address goes to XposedOrNot, which is open to everyone. Passwords
/// always go to Have I Been Pwned's free list, as the first five characters
/// of their SHA-1 hash: neither the password nor its whole hash is sent.
class BreachLookup {
  BreachLookup({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const _agent = {'user-agent': 'luma-breach-check'};
  static const _timeout = Duration(seconds: 20);
  static const _atOnce = 4;

  void close() => _client.close();

  Future<http.Response> _get(Uri uri, [Map<String, String>? headers]) async {
    final http.Response response;
    try {
      response = await _client
          .get(uri, headers: {..._agent, ...?headers})
          .timeout(_timeout);
    } catch (_) {
      throw const BreachLookupException(BreachLookupProblem.unavailable);
    }
    if (response.statusCode == 429) {
      throw const BreachLookupException(BreachLookupProblem.rateLimited);
    }
    return response;
  }

  /// The breaches [email] is in, newest first. Anything but a clear answer
  /// throws, so a fault is never shown as "nothing found".
  Future<List<BreachHit>> email(String email, {String? hibpKey}) async {
    final address = email.trim().toLowerCase();
    final key = hibpKey?.trim() ?? '';
    final hits = key.isEmpty
        ? await _xposedOrNot(address)
        : await _haveIBeenPwned(address, key);
    return hits..sort((a, b) => b.date.compareTo(a.date));
  }

  Future<List<BreachHit>> _haveIBeenPwned(String email, String key) async {
    final response = await _get(
      Uri.https('haveibeenpwned.com', '/api/v3/breachedaccount/$email', {
        'truncateResponse': 'false',
      }),
      {'hibp-api-key': key},
    );
    if (response.statusCode == 404) return [];
    if (response.statusCode == 401) {
      throw const BreachLookupException(BreachLookupProblem.invalidKey);
    }
    return _parse(
      response,
      (json) => [
        for (final b in json as List)
          BreachHit(
            title: b['Title'] as String? ?? b['Name'] as String,
            domain: b['Domain'] as String? ?? '',
            date: b['BreachDate'] as String? ?? '',
            records: (b['PwnCount'] as num?)?.toInt(),
            exposed: [
              ...(b['DataClasses'] as List? ?? const []).cast<String>(),
            ],
          ),
      ],
    );
  }

  Future<List<BreachHit>> _xposedOrNot(String email) async {
    final response = await _get(
      Uri.https('api.xposedornot.com', '/v1/breach-analytics', {
        'email': email,
      }),
    );
    if (response.statusCode == 404) {
      return _parse(response, (json) {
        if ((json as Map)['Error'] != 'Not found') {
          throw const FormatException();
        }
        return [];
      }, status: 404);
    }
    return _parse(response, (json) {
      final map = json as Map;
      if (!map.containsKey('ExposedBreaches')) throw const FormatException();
      final exposed = map['ExposedBreaches'] as Map?;
      if (exposed == null) return [];
      return [
        for (final b in exposed['breaches_details'] as List)
          BreachHit(
            title: b['breach'] as String,
            domain: b['domain'] as String? ?? '',
            date: '${b['xposed_date'] ?? ''}',
            records: int.tryParse('${b['xposed_records']}'),
            exposed: [
              for (final part in '${b['xposed_data'] ?? ''}'.split(';'))
                if (part.trim().isNotEmpty) part.trim(),
            ],
          ),
      ];
    });
  }

  static List<BreachHit> _parse(
    http.Response response,
    List<BreachHit> Function(Object? json) read, {
    int status = 200,
  }) {
    try {
      if (response.statusCode != status) throw const FormatException();
      return read(jsonDecode(utf8.decode(response.bodyBytes)));
    } catch (_) {
      throw const BreachLookupException(BreachLookupProblem.unavailable);
    }
  }

  /// How often each of these passwords was seen in a breach, by record id.
  /// Passwords that were never seen are left out.
  Future<Map<int, int>> passwords(
    List<PasswordRecord> records, {
    void Function(int done, int total)? onProgress,
  }) async {
    final byPrefix = <String, Map<String, List<int>>>{};
    for (final r in records) {
      if (r.decryptFailed || r.password.isEmpty) continue;
      final hash = sha1
          .convert(utf8.encode(r.password))
          .toString()
          .toUpperCase();
      ((byPrefix[hash.substring(0, 5)] ??= {})[hash.substring(5)] ??= []).add(
        r.id,
      );
    }
    final found = <int, int>{};
    final waiting = byPrefix.keys.toList();
    var done = 0;
    Future<void> work() async {
      while (waiting.isNotEmpty) {
        final prefix = waiting.removeLast();
        final wanted = byPrefix[prefix]!;
        final response = await _get(
          Uri.https('api.pwnedpasswords.com', '/range/$prefix'),
          const {'Add-Padding': 'true'},
        );
        if (response.statusCode != 200) {
          throw const BreachLookupException(BreachLookupProblem.unavailable);
        }
        for (final line in const LineSplitter().convert(response.body)) {
          final colon = line.indexOf(':');
          if (colon < 0) continue;
          final ids = wanted[line.substring(0, colon).toUpperCase()];
          final count = int.tryParse(line.substring(colon + 1).trim()) ?? 0;
          if (ids == null || count == 0) continue;
          for (final id in ids) {
            found[id] = count;
          }
        }
        onProgress?.call(++done, byPrefix.length);
      }
    }

    await Future.wait([for (var i = 0; i < _atOnce; i++) work()]);
    return found;
  }
}
