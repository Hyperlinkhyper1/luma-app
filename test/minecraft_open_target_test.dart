import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/game_log.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/world_level.dart';

void main() {
  test('the log tells which server or world the game went to', () async {
    final lines = StreamController<String>(sync: true);
    final log = LiveGameLog(lines.stream);
    lines.add('[12:00:00] [Render thread/INFO]: [CHAT] Connecting to a.b, 1');
    expect(log.hasOpenedSomething, isFalse);
    lines.add(
      '[12:00:01] [Render thread/INFO]: Connecting to play.example.com, 25565',
    );
    expect(log.server, (host: 'play.example.com', port: 25565));
    lines.add(
      '[12:00:02] [Server thread/INFO]: Starting integrated minecraft server '
      'version 26.3',
    );
    expect(log.server, isNull);
    expect(log.hasOpenedSomething, isTrue);
    log.dispose();
    await lines.close();
  });

  test('only a world whose lock is held is in use', () async {
    final world = await Directory.systemTemp.createTemp('luma-world');
    addTearDown(() => world.delete(recursive: true));
    final lock = File('${world.path}${Platform.pathSeparator}session.lock');
    await lock.writeAsString('x');
    expect(await WorldLevelFile(world).inUse(), isFalse);
    // Elsewhere a process doesn't see its own locks as taken.
    if (!Platform.isWindows) return;
    final held = await lock.open(mode: FileMode.append);
    await held.lock(FileLock.exclusive);
    expect(await WorldLevelFile(world).inUse(), isTrue);
    await held.close();
  });
}
