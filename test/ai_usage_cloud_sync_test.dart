import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/ai_usage/ai_usage_cloud_sync.dart';
import 'package:luma/features/plugins/installed/ai_usage/ai_usage_repository.dart';
import 'package:luma/features/plugins/installed/ai_usage/ai_usage_source.dart';
import 'package:luma/features/plugins/installed/ai_usage/ai_usage_stats.dart';
import 'package:luma/features/plugins/installed/ai_usage/antigravity_scanner.dart';
import 'package:luma/features/plugins/installed/ai_usage/claude_code_scanner.dart';
import 'package:luma/features/plugins/installed/ai_usage/codex_cli_scanner.dart';
import 'package:luma/features/plugins/installed/ai_usage/data/ai_usage_database.dart';
import 'package:luma/features/plugins/installed/ai_usage/freebuff_scanner.dart';
import 'package:luma/features/plugins/installed/ai_usage/opencode_scanner.dart';

/// An in-memory stand-in for the sync server's per-user object store, shared
/// between the "devices" in a test the way one account's server would be.
class _FakeServer {
  final objects = <String, ({Object? data, int version})>{};
  int puts = 0;
}

class _FakeStore implements AiUsageCloudStore {
  _FakeStore(this.server);

  final _FakeServer server;
  bool on = true;

  @override
  bool get available => on;

  @override
  bool get enabled => on;

  @override
  Future<Map<String, int>> list(String prefix) async => {
    for (final e in server.objects.entries)
      if (e.key.startsWith(prefix)) e.key: e.value.version,
  };

  @override
  Future<({Object? data, int version})?> get(String name) async =>
      server.objects[name];

  @override
  Future<int> put(
    String name,
    Object payload, {
    required int baseVersion,
  }) async {
    final current = server.objects[name]?.version ?? 0;
    if (current != baseVersion) throw StateError('conflict');
    server.puts++;
    // Round-trip through the same shape the real server hands back.
    server.objects[name] = (data: payload, version: current + 1);
    return current + 1;
  }
}

class _Device {
  _Device(this.name, _FakeServer server, this.directory)
    : db = AiUsageDatabase(NativeDatabase.memory()),
      store = _FakeStore(server);

  final String name;
  final Directory directory;
  final AiUsageDatabase db;
  final _FakeStore store;
  late final sync = AiUsageCloudSync(
    db: db,
    store: store,
    supportDirectoryProvider: () async => directory,
    deviceName: name,
  );

  Future<void> addTurn({required int input, required int output}) => db
      .into(db.aiUsageTurns)
      .insert(
        AiUsageTurnsCompanion.insert(
          sessionId: 'session-$name',
          timestamp: DateTime.utc(2026, 9, 1, 12),
          model: 'claude-sonnet-5',
          inputTokens: Value(input),
          outputTokens: Value(output),
          project: const Value('luma'),
          source: AiUsageSource.claudeCode,
          effort: const Value(AiEffort.high),
        ),
      );

  Future<int> totalInput() async => (await db.select(db.aiUsageTurns).get())
      .fold<int>(0, (sum, t) => sum + t.inputTokens);
}

void main() {
  // Two in-memory databases stand in for two devices on purpose.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late _FakeServer server;
  late Directory root;
  late _Device laptop;
  late _Device desktop;

  setUp(() async {
    server = _FakeServer();
    root = await Directory.systemTemp.createTemp('luma_ai_usage_sync_');
    laptop = _Device(
      'laptop',
      server,
      await Directory('${root.path}/laptop').create(),
    );
    desktop = _Device(
      'desktop',
      server,
      await Directory('${root.path}/desktop').create(),
    );
  });

  tearDown(() async {
    await laptop.db.close();
    await desktop.db.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('Luma routed model cost and provider survive device sync', () async {
    await laptop.db
        .into(laptop.db.aiUsageTurns)
        .insert(
          AiUsageTurnsCompanion.insert(
            sessionId: 'luma:chat:1',
            timestamp: DateTime.utc(2026, 9, 30),
            model: 'google/openai/gpt-4o-mini',
            source: AiUsageSource.luma,
            inputTokens: const Value(1000000),
            reportedCost: const Value(0.27),
            servingProvider: const Value('Novita'),
          ),
        );
    await laptop.sync.syncOnOpen();
    await desktop.sync.syncOnOpen();
    final row = (await desktop.db.select(desktop.db.aiUsageTurns).get()).single;
    expect(row.reportedCost, 0.27);
    expect(row.servingProvider, 'Novita');
    expect(costForRow(row), 0.27);
    expect(totals([row]).hasUnbillable, isFalse);
  });

  test(
    'backend calls are never uploaded and survive disabling device sync',
    () async {
      await laptop.db
          .into(laptop.db.aiUsageTurns)
          .insert(
            AiUsageTurnsCompanion.insert(
              sessionId: 'backend:owner:Classroom',
              timestamp: DateTime.utc(2026, 10, 4),
              model: 'openrouter/test/model',
              source: AiUsageSource.luma,
              inputTokens: const Value(100),
              deviceId: const Value('backend:owner'),
            ),
          );
      await laptop.addTurn(input: 20, output: 10);
      await laptop.sync.syncOnOpen();
      await desktop.sync.syncOnOpen();
      final desktopRows = await desktop.db
          .select(desktop.db.aiUsageTurns)
          .get();
      expect(desktopRows, hasLength(1));
      expect(desktopRows.single.inputTokens, 20);
      laptop.store.on = false;
      await laptop.sync.syncOnOpen();
      final laptopRows = await laptop.db.select(laptop.db.aiUsageTurns).get();
      expect(laptopRows, hasLength(2));
      expect(
        laptopRows.where((r) => r.deviceId == 'backend:owner'),
        hasLength(1),
      );
    },
  );

  test('sums usage across devices without re-uploading pulled turns', () async {
    await laptop.addTurn(input: 100, output: 10);
    await desktop.addTurn(input: 200, output: 20);
    await desktop.addTurn(input: 300, output: 30);

    await laptop.sync.syncOnOpen();
    await desktop.sync.syncOnOpen();
    await laptop.sync.syncOnOpen();

    expect(await laptop.totalInput(), 600);
    expect(await desktop.totalInput(), 600);

    final remote = await laptop.db.select(laptop.db.aiUsageRemoteDevices).get();
    expect(remote.single.name, 'desktop');
    expect(remote.single.turnCount, 2);

    // Each device's object holds only its own turns, so the sum never
    // double-counts no matter how many times the devices exchange.
    await desktop.sync.syncOnOpen();
    expect(await desktop.totalInput(), 600);
    expect(server.objects, hasLength(2));
  });

  test('pulled turns keep their usage details', () async {
    await desktop.addTurn(input: 42, output: 7);
    await desktop.sync.syncOnOpen();
    await laptop.sync.syncOnOpen();

    final turn = (await laptop.db.select(laptop.db.aiUsageTurns).get()).single;
    expect(turn.deviceId, isNotNull);
    expect(turn.model, 'claude-sonnet-5');
    expect(turn.project, 'luma');
    expect(turn.effort, AiEffort.high);
    expect(turn.outputTokens, 7);
    expect(
      turn.timestamp.isAtSameMomentAs(DateTime.utc(2026, 9, 1, 12)),
      isTrue,
    );
  });

  test('closing only uploads when something new was scanned', () async {
    await laptop.addTurn(input: 1, output: 1);
    await laptop.sync.syncOnOpen();
    final afterOpen = server.puts;

    await laptop.sync.pushOnClose();
    expect(server.puts, afterOpen);

    await laptop.addTurn(input: 5, output: 5);
    await laptop.sync.pushOnClose();
    expect(server.puts, afterOpen + 1);

    await desktop.sync.syncOnOpen();
    expect(await desktop.totalInput(), 6);
  });

  test('turning sync off drops other devices\' usage', () async {
    await desktop.addTurn(input: 50, output: 5);
    await laptop.addTurn(input: 10, output: 1);
    await desktop.sync.syncOnOpen();
    await laptop.sync.syncOnOpen();
    expect(await laptop.totalInput(), 60);

    laptop.store.on = false;
    await laptop.sync.syncOnOpen();

    expect(await laptop.totalInput(), 10);
    expect(
      await laptop.db.select(laptop.db.aiUsageRemoteDevices).get(),
      isEmpty,
    );
  });

  test('nothing is sent while sync is unavailable', () async {
    laptop.store.on = false;
    await laptop.addTurn(input: 1, output: 1);
    await laptop.sync.syncOnOpen();
    await laptop.sync.pushOnClose();
    expect(server.objects, isEmpty);
  });

  test('object names fit the server\'s collection name rule', () async {
    await laptop.addTurn(input: 1, output: 1);
    await laptop.sync.syncOnOpen();
    final name = server.objects.keys.single;
    expect(RegExp(r'^[a-z0-9_]{1,32}$').hasMatch(name), isTrue);
  });

  test('refreshing the page pulls other devices in straight away', () async {
    await laptop.addTurn(input: 100, output: 10);
    await laptop.sync.syncOnOpen();
    final repo = AiUsageRepository(
      desktop.db,
      claudeScanner: const _NoClaude(),
      codexScanner: const _NoCodex(),
      antigravityScanner: const _NoAntigravity(),
      opencodeScanner: const _NoOpencode(),
      freebuffScanner: const _NoFreebuff(),
      cloudSync: desktop.sync.syncOnOpen,
    );
    addTearDown(repo.dispose);
    await desktop.addTurn(input: 5, output: 1);

    await repo.refresh();

    expect(await desktop.totalInput(), 105);
    expect(repo.remoteDevices.map((d) => d.name), ['laptop']);
    expect(repo.scanning, isFalse);
    expect(server.objects, hasLength(2));
  });

  test('a failed cloud sync still finishes the refresh', () async {
    final repo = AiUsageRepository(
      desktop.db,
      claudeScanner: const _NoClaude(),
      codexScanner: const _NoCodex(),
      antigravityScanner: const _NoAntigravity(),
      opencodeScanner: const _NoOpencode(),
      freebuffScanner: const _NoFreebuff(),
      cloudSync: () async => throw const SocketException('offline'),
    );
    addTearDown(repo.dispose);

    await repo.refresh();

    expect(repo.scanning, isFalse);
    expect(repo.lastScanAt, isNotNull);
  });
}

class _NoClaude extends ClaudeCodeScanner {
  const _NoClaude();

  @override
  Future<ClaudeCodeScanResult> scan(AiUsageDatabase db) async =>
      ClaudeCodeScanResult.unavailable;
}

class _NoCodex extends CodexCliScanner {
  const _NoCodex();

  @override
  Future<CodexCliScanResult> scan(AiUsageDatabase db) async =>
      CodexCliScanResult.unavailable;
}

class _NoAntigravity extends AntigravityScanner {
  const _NoAntigravity();

  @override
  Future<AntigravityScanResult> scan(AiUsageDatabase db) async =>
      AntigravityScanResult.unavailable;
}

class _NoOpencode extends OpencodeScanner {
  const _NoOpencode();

  @override
  Future<OpencodeScanResult> scan(AiUsageDatabase db) async =>
      OpencodeScanResult.unavailable;
}

class _NoFreebuff extends FreebuffScanner {
  const _NoFreebuff();

  @override
  Future<FreebuffScanResult> scan(AiUsageDatabase db) async =>
      FreebuffScanResult.unavailable;
}
