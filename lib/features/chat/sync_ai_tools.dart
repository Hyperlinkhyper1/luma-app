import '../../account/plan.dart';
import '../../sync/sync_service.dart';
import '../../sync/sync_state.dart';
import 'providers/ai_client.dart';

/// Asks the user, outside the chat, whether the listed features may start
/// syncing. Returns true only on an explicit yes.
typedef SyncEnableConfirm = Future<bool> Function(List<String> labels);

/// The Assistant's view of Account → Sync: it can read which features sync
/// and, after the user confirms in a dialog, switch more of them on. It never
/// turns syncing off and never goes past the plan's slot limit.
class SyncAiTools {
  SyncAiTools(this._sync, {required this.confirm});

  final SyncService _sync;

  /// Shows the user the features about to sync; nothing changes without a yes.
  final SyncEnableConfirm confirm;

  static const listName = 'list_sync_collections';
  static const enableName = 'enable_sync';
  static const names = {listName, enableName};

  static const schemas = [
    AiToolDefinition(
      name: listName,
      description:
          'Read luma sync: whether this device has an account, the plan’s '
          'limit on synced features, and every feature (plugin) with its id, '
          'name and whether it already syncs. Call this before enable_sync.',
      parameters: {'type': 'object', 'properties': {}, 'required': []},
    ),
    AiToolDefinition(
      name: enableName,
      description:
          'Turn on syncing for luma features by id (from '
          'list_sync_collections). luma shows the user a confirmation dialog '
          'listing them; nothing changes unless they accept. Only features '
          'up to the plan’s free slots are enabled; the rest come back as '
          'skipped with a reason. It cannot turn syncing off.',
      parameters: {
        'type': 'object',
        'properties': {
          'collection_ids': {
            'type': 'array',
            'items': {'type': 'string'},
            'minItems': 1,
            'description': 'Feature ids from list_sync_collections.',
          },
        },
        'required': ['collection_ids'],
      },
    ),
  ];

  Future<Map<String, dynamic>> execute(
    String name,
    Map<String, dynamic> input,
  ) async {
    switch (name) {
      case listName:
        return _list();
      case enableName:
        return _enable(input);
      default:
        return {'status': 'error', 'message': 'Unknown tool "$name".'};
    }
  }

  Map<String, dynamic>? _noAccount() {
    if (_sync.p2pReady) return null;
    return {
      'status': 'needs_account',
      'message':
          'This device has no luma account yet. Tell the user to open '
          'Account → Sync and sign in or create one first (navigate_luma '
          'destination "account-sync").',
    };
  }

  int? get _limit => _sync.syncCollectionLimit?.call();

  Map<String, dynamic> _list() {
    final noAccount = _noAccount();
    if (noAccount != null) return noAccount;
    final limit = _limit;
    final used = _sync.enabledSyncCollectionCount;
    return {
      'status': 'ok',
      'mode': _sync.signedIn ? 'cloud' : 'local_network_only',
      'server_ready': _sync.serverReady,
      'slot_limit': limit ?? 'unlimited',
      'slots_used': used,
      if (limit != null) 'slots_free': (limit - used).clamp(0, limit),
      'always_synced': [
        for (final c in _sync.collections)
          if (isAutomaticSyncCollection(c.id)) c.label,
      ],
      'features': [
        for (final c in _sync.collections)
          if (!isAutomaticSyncCollection(c.id))
            {
              'id': c.id,
              'name': c.label,
              'syncing': _sync.isEnabled(c.id),
              if (!_sync.planAllowsCollection(c.id))
                'needs_plan': planById(c.minPlanId!).name,
            },
      ],
    };
  }

  Future<Map<String, dynamic>> _enable(Map<String, dynamic> input) async {
    final noAccount = _noAccount();
    if (noAccount != null) return noAccount;
    final raw = input['collection_ids'];
    final ids = <String>{
      if (raw is List)
        for (final id in raw)
          if (id is String && id.trim().isNotEmpty) id.trim(),
    };
    if (ids.isEmpty) {
      return {
        'status': 'needs_info',
        'message':
            'Missing collection_ids; call list_sync_collections and ask the '
            'user which features to sync.',
      };
    }

    final alreadySyncing = <String>[];
    final skipped = <Map<String, String>>[];
    final wanted = <String>[];
    for (final id in ids) {
      final collection = _sync.collectionById(id);
      if (collection == null) {
        skipped.add({'id': id, 'reason': 'unknown id'});
      } else if (isAutomaticSyncCollection(id) || _sync.isEnabled(id)) {
        alreadySyncing.add(collection.label);
      } else if (!_sync.planAllowsCollection(id)) {
        skipped.add({
          'id': id,
          'reason': 'needs the ${planById(collection.minPlanId!).name} plan',
        });
      } else {
        wanted.add(id);
      }
    }

    final limit = _limit;
    final free = limit == null
        ? wanted.length
        : (limit - _sync.enabledSyncCollectionCount).clamp(0, limit);
    final toEnable = wanted.take(free).toList();
    for (final id in wanted.skip(free)) {
      skipped.add({
        'id': id,
        'reason': 'plan limit of $limit synced features reached',
      });
    }

    if (toEnable.isEmpty) {
      return {
        'status': 'nothing_to_enable',
        'already_syncing': alreadySyncing,
        'skipped': skipped,
      };
    }

    final labels = [for (final id in toEnable) _sync.collectionById(id)!.label];
    if (!await confirm(labels)) {
      return {
        'status': 'declined',
        'message':
            'The user declined in the confirmation dialog. Nothing changed; '
            'do not retry unless they ask again.',
      };
    }

    final enabled = <String>[];
    for (final id in toEnable) {
      final label = _sync.collectionById(id)!.label;
      try {
        await _sync.enableCollection(id);
        enabled.add(label);
      } on SyncLimitExceededException catch (e) {
        skipped.add({
          'id': id,
          'reason': 'plan limit of ${e.limit} synced features reached',
        });
      } on SyncPlanRequiredException catch (e) {
        skipped.add({
          'id': id,
          'reason': 'needs the ${planById(e.requiredPlanId).name} plan',
        });
      }
    }
    return {
      'status': enabled.isEmpty ? 'nothing_enabled' : 'enabled',
      'enabled': enabled,
      'already_syncing': alreadySyncing,
      'skipped': skipped,
      'syncs_through': _sync.signedIn
          ? 'the luma server, to every signed-in device'
          : 'the local network, to paired devices',
    };
  }
}
