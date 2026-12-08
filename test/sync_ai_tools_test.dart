import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/sync_ai_tools.dart';
import 'package:luma/sync/sync_collections.dart';
import 'package:luma/sync/sync_service.dart';

JsonStoreSyncCollection collection(String id, {String? minPlanId}) {
  return JsonStoreSyncCollection(
    id: id,
    label: 'Label $id',
    icon: Icons.sync_rounded,
    minPlanId: minPlanId,
    listenable: ChangeNotifier(),
    exporter: () async => const <String, Object?>{},
    importer: (_) async {},
  );
}

Future<SyncService> makeService({
  String plan = 'core',
  int? limit,
  bool account = true,
}) async {
  final sync = SyncService(
    syncCollectionLimit: () => limit,
    currentPlanId: () => plan,
    collections: [
      collection('settings'),
      collection('notes'),
      collection('calendar'),
      collection('finance'),
      collection('airline_tycoon', minPlanId: 'orbit'),
    ],
  );
  addTearDown(sync.dispose);
  await sync.init();
  if (account) {
    await sync.setLocalAccount(
      email: 'sync-tools@example.com',
      password: 'sync-tools-test-password',
    );
  }
  return sync;
}

void main() {
  setUpAll(TestWidgetsFlutterBinding.ensureInitialized);

  test('without an account it points to Account → Sync', () async {
    final sync = await makeService(account: false);
    final tools = SyncAiTools(sync, confirm: (_) async => true);
    final result = await tools.execute(SyncAiTools.listName, {});
    expect(result['status'], 'needs_account');
    expect(result['message'], contains('account-sync'));
  });

  test('lists features, slots and plan locks', () async {
    final sync = await makeService(limit: 2);
    await sync.enableCollection('notes');
    final tools = SyncAiTools(sync, confirm: (_) async => true);
    final result = await tools.execute(SyncAiTools.listName, {});
    expect(result['slot_limit'], 2);
    expect(result['slots_used'], 1);
    expect(result['slots_free'], 1);
    final features = result['features'] as List;
    expect(features.map((f) => f['id']), isNot(contains('settings')));
    expect(
      features.firstWhere((f) => f['id'] == 'notes')['syncing'],
      isTrue,
    );
    expect(
      features.firstWhere((f) => f['id'] == 'airline_tycoon')['needs_plan'],
      isNotNull,
    );
  });

  test('nothing changes when the user declines', () async {
    final sync = await makeService();
    List<String>? asked;
    final tools = SyncAiTools(sync, confirm: (labels) async {
      asked = labels;
      return false;
    });
    final result = await tools.execute(SyncAiTools.enableName, {
      'collection_ids': ['notes'],
    });
    expect(result['status'], 'declined');
    expect(asked, ['Label notes']);
    expect(sync.isEnabled('notes'), isFalse);
  });

  test('enables up to the plan limit and skips the rest', () async {
    final sync = await makeService(limit: 2);
    await sync.enableCollection('notes');
    List<String>? asked;
    final tools = SyncAiTools(sync, confirm: (labels) async {
      asked = labels;
      return true;
    });
    final result = await tools.execute(SyncAiTools.enableName, {
      'collection_ids': [
        'notes',
        'calendar',
        'finance',
        'airline_tycoon',
        'nope',
      ],
    });
    expect(result['status'], 'enabled');
    expect(asked, ['Label calendar']);
    expect(result['enabled'], ['Label calendar']);
    expect(result['already_syncing'], ['Label notes']);
    final skipped = {
      for (final s in result['skipped'] as List) s['id']: s['reason'],
    };
    expect(skipped.keys, containsAll(['finance', 'airline_tycoon', 'nope']));
    expect(skipped['finance'], contains('limit'));
    expect(sync.isEnabled('calendar'), isTrue);
    expect(sync.isEnabled('finance'), isFalse);
    expect(sync.isEnabled('airline_tycoon'), isFalse);
  });

  test('does not ask when nothing can be enabled', () async {
    final sync = await makeService(limit: 0);
    var asked = false;
    final tools = SyncAiTools(sync, confirm: (_) async => asked = true);
    final result = await tools.execute(SyncAiTools.enableName, {
      'collection_ids': ['notes'],
    });
    expect(result['status'], 'nothing_to_enable');
    expect(asked, isFalse);
  });
}
