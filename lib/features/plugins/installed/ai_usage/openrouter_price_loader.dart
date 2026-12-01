import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'ai_usage_pricing_openrouter.dart';
import 'leaderboard/ai_catalog_repository.dart' show kAiCatalogCacheDir;

/// OpenRouter's public model list. No key, no account and nothing about the
/// user is sent: a plain GET, the same for everyone. It is not a luma server,
/// so the server-access gate does not apply.
final Uri kOpenRouterModelsUrl = Uri.parse('https://openrouter.ai/api/v1/models');

/// How long a fetched price list is trusted before it is fetched again.
const Duration kOpenRouterPricesMaxAge = Duration(hours: 24);

/// Fills [OpenRouterPriceBook.instance]: the cached copy first, then a fresh
/// download once the cache is older than [kOpenRouterPricesMaxAge]. The
/// cache lives in `ai_catalog_cache`, which the storage meter already skips.
class OpenRouterPriceLoader {
  OpenRouterPriceLoader({
    http.Client Function()? clientFactory,
    Future<File> Function()? cacheFile,
  })  : _clientFactory = clientFactory ?? http.Client.new,
        _cacheFileFactory = cacheFile ?? _defaultCacheFile;

  final http.Client Function() _clientFactory;
  final Future<File> Function() _cacheFileFactory;
  bool _cacheRead = false;
  bool _busy = false;
  DateTime? _fetchedAt;

  /// Brings the price book up to date. Returns true when its contents
  /// changed. Never throws: a failed fetch leaves whatever was there.
  Future<bool> refresh({DateTime? now}) async {
    if (_busy) return false;
    _busy = true;
    var changed = false;
    try {
      if (!_cacheRead) {
        _cacheRead = true;
        changed = await _readCache();
      }
      final at = now ?? DateTime.now();
      final fetchedAt = _fetchedAt;
      if (fetchedAt != null && at.difference(fetchedAt) < kOpenRouterPricesMaxAge) {
        return changed;
      }
      final client = _clientFactory();
      try {
        final response = await client
            .get(kOpenRouterModelsUrl, headers: {'Accept': 'application/json'})
            .timeout(const Duration(seconds: 15));
        if (response.statusCode != 200) return changed;
        final prices = parseOpenRouterModels(jsonDecode(response.body));
        if (prices.isEmpty) return changed;
        OpenRouterPriceBook.instance.adopt(prices);
        _fetchedAt = at;
        await _writeCache(prices, at);
        return true;
      } finally {
        client.close();
      }
    } catch (error) {
      debugPrint('OpenRouter price refresh failed: $error');
      return changed;
    } finally {
      _busy = false;
    }
  }

  Future<bool> _readCache() async {
    try {
      final file = await _cacheFileFactory();
      if (!await file.exists()) return false;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return false;
      final prices = openRouterPricesFromJson(decoded['prices']);
      if (prices.isEmpty) return false;
      final at = decoded['fetchedAtMs'];
      if (at is num) {
        _fetchedAt = DateTime.fromMillisecondsSinceEpoch(at.toInt());
      }
      OpenRouterPriceBook.instance.adopt(prices);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _writeCache(List<OpenRouterPrice> prices, DateTime at) async {
    try {
      final file = await _cacheFileFactory();
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode({
        'fetchedAtMs': at.millisecondsSinceEpoch,
        'prices': openRouterPricesToJson(prices),
      }));
    } catch (_) {
      // Only costs a download on the next launch.
    }
  }

  static Future<File> _defaultCacheFile() async {
    final dir = await getApplicationSupportDirectory();
    final sep = Platform.pathSeparator;
    return File('${dir.path}$sep$kAiCatalogCacheDir${sep}openrouter_prices.json');
  }
}
