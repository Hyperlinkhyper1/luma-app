import 'dart:convert';
import 'dart:io';

import 'ai_mode_routing.dart';
import 'store.dart';
import 'util.dart';

/// What the app sends as `model` to pick a limited model: `promo:<id>`.
const kPromoModePrefix = 'promo:';

const kDefaultPromoName = 'Luma Shooting Star';

String? promoIdOfMode(String mode) => mode.startsWith(kPromoModePrefix)
    ? mode.substring(kPromoModePrefix.length)
    : null;

/// A limited-time Assistant model handed out from the dashboard's Messages
/// tab ("Luma Shooting Star"): its own route, a token allowance per account
/// and a window it can be used in. Every token is counted here from what
/// the provider reports, never from the app, and it never touches the
/// plan's usage limit.
class PromoModel {
  PromoModel({
    required this.id,
    required this.name,
    required this.route,
    required this.tokensPerUser,
    required this.startsAtMs,
    required this.endsAtMs,
    required this.audience,
    required this.createdAtMs,
    List<String>? recipientUserIds,
    Set<String>? planIds,
    Map<String, int>? usedTokensByUserId,
    this.messageId,
    this.endedAtMs,
  })  : recipientUserIds = recipientUserIds ?? [],
        planIds = planIds ?? {},
        usedTokensByUserId = usedTokensByUserId ?? {};

  static const audienceAll = 'all';
  static const audienceSelected = 'selected';

  final String id;
  final String name;
  final AiModeRoute route;
  final int tokensPerUser;
  final int startsAtMs;
  final int endsAtMs;
  final String audience;
  final int createdAtMs;

  /// Meaningful only for [audienceSelected].
  final List<String> recipientUserIds;

  /// Which subscriptions qualify ('core', 'orbit', 'nova'). Empty means
  /// every plan. Checked on every request, so an account that downgrades
  /// loses the model straight away.
  final Set<String> planIds;
  final Map<String, int> usedTokensByUserId;

  /// The announcement it went out with, if any.
  final String? messageId;

  /// Set when the operator ended it early.
  int? endedAtMs;

  String get mode => '$kPromoModePrefix$id';

  int get effectiveEndMs =>
      endedAtMs != null && endedAtMs! < endsAtMs ? endedAtMs! : endsAtMs;

  bool isLive(int nowMs) => nowMs >= startsAtMs && nowMs < effectiveEndMs;

  /// Unlike a broadcast message, "all users" includes accounts created
  /// while the model is running.
  bool isFor(StoredUser user) =>
      (audience == audienceAll || recipientUserIds.contains(user.id)) &&
      (planIds.isEmpty || planIds.contains(user.planId));

  int usedBy(String userId) => usedTokensByUserId[userId] ?? 0;

  int remainingFor(String userId) =>
      (tokensPerUser - usedBy(userId)).clamp(0, tokensPerUser);

  int get totalUsed => usedTokensByUserId.values.fold(0, (a, b) => a + b);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'route': route.toJson(),
        'tokensPerUser': tokensPerUser,
        'startsAtMs': startsAtMs,
        'endsAtMs': endsAtMs,
        'audience': audience,
        'createdAtMs': createdAtMs,
        'recipientUserIds': recipientUserIds,
        'planIds': planIds.toList(),
        'usedTokensByUserId': usedTokensByUserId,
        if (messageId != null) 'messageId': messageId,
        if (endedAtMs != null) 'endedAtMs': endedAtMs,
      };

  static PromoModel? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final route = AiModeRoute.fromJson(raw['route']);
    final id = raw['id'];
    if (route == null || id is! String) return null;
    int intOf(Object? v) => v is num ? v.toInt() : 0;
    return PromoModel(
      id: id,
      name: raw['name'] as String? ?? kDefaultPromoName,
      route: route,
      tokensPerUser: intOf(raw['tokensPerUser']),
      startsAtMs: intOf(raw['startsAtMs']),
      endsAtMs: intOf(raw['endsAtMs']),
      audience: raw['audience'] as String? ?? audienceAll,
      createdAtMs: intOf(raw['createdAtMs']),
      recipientUserIds:
          (raw['recipientUserIds'] as List? ?? const []).cast<String>().toList(),
      planIds: (raw['planIds'] as List? ?? const []).cast<String>().toSet(),
      usedTokensByUserId: {
        if (raw['usedTokensByUserId'] case final Map used)
          for (final e in used.entries)
            if (e.key is String && e.value is num)
              e.key as String: (e.value as num).toInt(),
      },
      messageId: raw['messageId'] as String?,
      endedAtMs:
          raw['endedAtMs'] is num ? (raw['endedAtMs'] as num).toInt() : null,
    );
  }
}

/// Every limited model ever created, kept in `promo_models.json`.
class PromoModelStore {
  PromoModelStore(String dataDir) : _file = File('$dataDir/promo_models.json') {
    _load();
  }

  final File _file;
  final Map<String, PromoModel> byId = {};
  final AsyncLock _lock = AsyncLock();
  final Set<String> _inFlight = {};

  void _load() {
    try {
      if (!_file.existsSync()) return;
      final decoded = jsonDecode(_file.readAsStringSync());
      if (decoded is! List) return;
      for (final raw in decoded) {
        final promo = PromoModel.fromJson(raw);
        if (promo != null) byId[promo.id] = promo;
      }
    } catch (e) {
      stderr.writeln('[luma] could not read ${_file.path}: $e');
    }
  }

  Future<void> _save() => atomicWriteString(
      _file.path, jsonEncode(byId.values.map((p) => p.toJson()).toList()));

  /// Newest first.
  List<PromoModel> get all => byId.values.toList()
    ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));

  /// The models [user] may pick right now, used up or not.
  List<PromoModel> liveFor(StoredUser user, {int? nowMs}) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    return [
      for (final p in all)
        if (p.isLive(now) && p.isFor(user)) p,
    ];
  }

  Future<void> add(PromoModel promo) => _lock.synchronized(() async {
        byId[promo.id] = promo;
        await _save();
      });

  Future<bool> end(String id) => _lock.synchronized(() async {
        final promo = byId[id];
        if (promo == null) return false;
        promo.endedAtMs ??= DateTime.now().millisecondsSinceEpoch;
        await _save();
        return true;
      });

  Future<bool> remove(String id) => _lock.synchronized(() async {
        if (byId.remove(id) == null) return false;
        await _save();
        return true;
      });

  /// Takes the one request slot [userId] has on [id] for a turn that may
  /// cost up to [tokens]. False while another turn of theirs is still
  /// running on it, or when [tokens] is more than they have left, so
  /// parallel requests can't each spend the same last tokens.
  bool reserve(String id, String userId, int tokens) {
    final promo = byId[id];
    if (promo == null || tokens > promo.remainingFor(userId)) return false;
    return _inFlight.add('$id|$userId');
  }

  bool isBusy(String id, String userId) => _inFlight.contains('$id|$userId');

  /// Settles a [reserve]d turn to what the provider reported it cost.
  Future<void> settle(String id, String userId, int tokens) =>
      _lock.synchronized(() async {
        _inFlight.remove('$id|$userId');
        final promo = byId[id];
        if (promo == null || tokens <= 0) return;
        promo.usedTokensByUserId[userId] = promo.usedBy(userId) + tokens;
        await _save();
      });

  /// Gives a [reserve]d slot back for a turn that never reached a model.
  void release(String id, String userId) => _inFlight.remove('$id|$userId');
}

/// A rough upper-bound token count for a request's input, so a turn is
/// only started when the allowance can cover it. Roughly four bytes per
/// token, rounded up; images count as a flat 1,500 each.
int estimatePromptTokens(Map<String, dynamic> body) {
  var images = 0;
  var bytes = 0;
  void walk(Object? node) {
    if (node is Map) {
      if (node['type'] == 'image_url') {
        images++;
        return;
      }
      for (final e in node.entries) {
        bytes += e.key.toString().length + 4;
        walk(e.value);
      }
    } else if (node is List) {
      node.forEach(walk);
    } else if (node is String) {
      bytes += utf8.encode(node).length;
    } else if (node != null) {
      bytes += node.toString().length;
    }
  }

  walk(body['messages']);
  walk(body['tools']);
  return (bytes / 4).ceil() + images * 1500;
}
