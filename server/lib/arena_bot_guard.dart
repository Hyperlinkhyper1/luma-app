import 'dart:convert';
import 'dart:io';

/// Decides when an anonymous website vote looks scripted and must come with
/// a solved captcha (Cloudflare Turnstile) before it counts.
///
/// A real visitor votes from the Benchmarks page in a browser: the request
/// carries a browser user agent and the website's Origin, and votes are a
/// few seconds apart because each one waits for two scenes to load and the
/// names to be revealed. Anything else (a script, a headless browser, a
/// burst of votes) is suspect. Solving the captcha trusts the voter for
/// [trustFor] or [trustedVotes] votes, whichever runs out first.
class ArenaBotGuard {
  ArenaBotGuard({
    this.allowedOrigins = const {
      'https://wiki.luma-app.cc',
    },
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// Origins a browser vote may come from, besides a local `astro dev`.
  final Set<String> allowedOrigins;
  final DateTime Function() _clock;

  static const trustFor = Duration(minutes: 30);
  static const trustedVotes = 60;

  /// Less time than this between two votes can't include looking at both
  /// scenes; the page itself waits longer than this before the next pair.
  static const minGap = Duration(milliseconds: 1500);

  /// More votes than this in a minute, or in an hour, is a burst.
  static const perMinute = 12;
  static const perHour = 150;

  static final RegExp _botAgent = RegExp(
    r'bot|crawl|spider|slurp|curl|wget|python|httpx|aiohttp|go-http|java/|'
    r'okhttp|node-fetch|undici|axios|libwww|headless|phantom|selenium|'
    r'puppeteer|playwright|scrapy|postman|insomnia',
    caseSensitive: false,
  );

  final Map<String, List<int>> _votes = {};
  final Map<String, ({int untilMs, int left})> _trusted = {};
  int _sincePrune = 0;

  static bool _localOrigin(String origin) =>
      RegExp(r'^http://(localhost|127\.0\.0\.1)(:\d+)?$').hasMatch(origin);

  bool isAllowedOrigin(String origin) =>
      allowedOrigins.contains(origin) || _localOrigin(origin);

  /// Why a vote from [voter] would be treated as a bot, or null when it
  /// looks like a person (or the voter solved a captcha recently).
  String? suspicion(String voter, {String? userAgent, String? origin}) {
    if (_isTrusted(voter)) return null;
    final agent = userAgent?.trim() ?? '';
    if (agent.isEmpty || !agent.startsWith('Mozilla/')) return 'agent';
    if (_botAgent.hasMatch(agent)) return 'agent';
    final from = origin?.trim() ?? '';
    if (!isAllowedOrigin(from)) return 'origin';
    final now = _clock().millisecondsSinceEpoch;
    final times = _votes[voter] ?? const <int>[];
    if (times.isNotEmpty && now - times.last < minGap.inMilliseconds) {
      return 'too_fast';
    }
    final minute = times.where((t) => now - t < 60000).length;
    if (minute >= perMinute) return 'burst';
    final hour = times.where((t) => now - t < 3600000).length;
    if (hour >= perHour) return 'burst';
    return null;
  }

  bool _isTrusted(String voter) {
    final trust = _trusted[voter];
    if (trust == null) return false;
    if (trust.left <= 0 || _clock().millisecondsSinceEpoch >= trust.untilMs) {
      _trusted.remove(voter);
      return false;
    }
    return true;
  }

  /// Marks [voter] as a person after a solved captcha.
  void trust(String voter) {
    _trusted[voter] = (
      untilMs: _clock().add(trustFor).millisecondsSinceEpoch,
      left: trustedVotes,
    );
  }

  /// Records a vote that counted.
  void recordVote(String voter) {
    final now = _clock().millisecondsSinceEpoch;
    final times = _votes.putIfAbsent(voter, () => <int>[]);
    times
      ..removeWhere((t) => now - t >= 3600000)
      ..add(now);
    final trust = _trusted[voter];
    if (trust != null) {
      _trusted[voter] = (untilMs: trust.untilMs, left: trust.left - 1);
    }
    if (++_sincePrune > 500) {
      _sincePrune = 0;
      _votes.removeWhere((_, t) => t.isEmpty || now - t.last >= 3600000);
      _trusted.removeWhere((_, t) => now >= t.untilMs);
    }
  }
}

/// Checks a Turnstile token with Cloudflare's siteverify endpoint.
typedef CaptchaVerifier = Future<bool> Function(String token, String remoteIp);

/// The real [CaptchaVerifier]. Fails closed: any error means "not solved".
CaptchaVerifier turnstileVerifier(String secret) =>
    (String token, String remoteIp) async {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 10);
      try {
        final request = await client.postUrl(Uri.parse(
            'https://challenges.cloudflare.com/turnstile/v0/siteverify'));
        request.headers.contentType =
            ContentType('application', 'x-www-form-urlencoded');
        request.write(Uri(queryParameters: {
          'secret': secret,
          'response': token,
          if (remoteIp.isNotEmpty) 'remoteip': remoteIp,
        }).query);
        final response =
            await request.close().timeout(const Duration(seconds: 10));
        final body = await response
            .transform(utf8.decoder)
            .join()
            .timeout(const Duration(seconds: 10));
        final json = jsonDecode(body);
        return json is Map && json['success'] == true;
      } catch (_) {
        return false;
      } finally {
        client.close(force: true);
      }
    };
