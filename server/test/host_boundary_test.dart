import 'dart:io';

import 'package:luma_sync_server/store.dart';
import 'package:test/test.dart';

/// What keeps a compromised server container from reaching the host it runs
/// on. These are deploy files, not Dart, so nothing else would notice them
/// drifting back: the wiki mount was writable, and the watcher ran
/// `docker compose up` in that same folder, so code execution in luma-sync
/// could plant a compose file and start a privileged container.
void main() {
  /// [file]'s lines without comments or blank lines.
  List<String> code(String file) => File(file)
      .readAsLinesSync()
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty && !line.startsWith('#'))
      .toList();

  group('docker-compose.yml', () {
    final compose = code('docker-compose.yml');

    test('mounts the wiki read-only, apart from the folders the editor writes',
        () {
      final wikiMounts =
          compose.where((line) => line.startsWith('- ../wiki')).toList();
      expect(wikiMounts, contains('- ../wiki:/wiki:ro'));
      final writable = wikiMounts.where((line) => !line.endsWith(':ro'));
      expect(writable.toSet(), {
        '- ../wiki/source/src/content:/wiki/source/src/content',
        '- ../wiki/source/public/images/uploads:/wiki/source/public/images/uploads',
      });
    });

    test('hands no container the Docker socket or the host itself', () {
      for (final line in compose) {
        expect(line, isNot(contains('docker.sock')));
        expect(line, isNot(matches(RegExp(r'^privileged:\s*true'))));
        expect(line, isNot(matches(RegExp(r'^pid:\s*"?host'))));
        expect(line, isNot(matches(RegExp(r'^network_mode:\s*"?host'))));
      }
    });

    test('mounts the host /proc only when the operator opts in', () {
      expect(compose.where((line) => line.startsWith('- /proc')), isEmpty);
      expect(compose,
          contains(r'- ${LUMA_HOST_PROC_MOUNT:-/dev/null}:/host/proc:ro'));
    });

    test('lets Caddy be bound to loopback behind a tunnel', () {
      expect(compose, contains(r'- "${LUMA_HTTP_LISTEN:-80}:80"'));
      expect(compose, contains(r'- "${LUMA_HTTPS_LISTEN:-443}:443"'));
    });
  });

  // Cloudflare Access guards /admin on one hostname. The bare domain was
  // added later, and its /admin/login answered the whole internet.
  test('Caddy serves the admin dashboard on LUMA_DOMAIN only', () {
    final caddy = code('Caddyfile').join('\n');
    expect(
        caddy,
        contains('@strayAdmin {\n'
            'path /admin /admin/*\n'
            r'not host {$LUMA_DOMAIN}'
            '\n}\n'
            r'redir @strayAdmin https://{$LUMA_DOMAIN}/admin 302'));
  });

  test('no copy of .env gets into an image build', () {
    for (final file in ['.dockerignore', '../supermarket-db/.dockerignore']) {
      expect(code(file), contains('.env*'), reason: file);
    }
  });

  group('deploy-watcher.sh', () {
    final watcher = code('deploy-watcher.sh').join('\n');

    test('never runs docker compose from the shared wiki folder', () {
      expect(watcher, isNot(matches(RegExp(r'cd\s+"?\$WIKI_'))));
      expect(watcher,
          isNot(matches(RegExp(r'compose\s+(up|start|restart|stop)[^\n]*WIKI'))));
      expect(watcher,
          contains('label=com.docker.compose.project.working_dir='));
    });

    test('looks for the wiki in the folder no container can write first', () {
      expect(
          watcher,
          contains(r'for dir in "$WIKI_COMPOSE_DIR" "$REPO_PATH/wiki-stack" '
              r'"$REPO_PATH/wiki"; do'));
    });

    test('a deploy that updates the script rebuilds with the new copy', () {
      final reset = watcher.indexOf('git reset --hard');
      final handOver =
          watcher.indexOf(r'bash "$SCRIPT_DIR/deploy-watcher.sh" --rebuild');
      final entry = watcher.indexOf(r'if [ "${1:-}" = "--rebuild" ]; then');
      final locks = watcher.indexOf(r'rm -f "$LOCK_FILE" "$UPDATE_LOCK_FILE"');
      expect(reset, isNonNegative);
      expect(handOver, greaterThan(reset));
      expect(entry, greaterThan(handOver));
      expect(locks, greaterThan(entry));
    });

    test('a deploy builds what faces the internet on patched base images', () {
      expect(
          watcher,
          contains(r'docker compose build --pull '
              r'--build-arg "PATCH_WEEK=$(date +%G-%V)" "$@"'));
      for (final file in ['Renderer.Dockerfile', 'arena_browser/Dockerfile']) {
        final lines = code(file);
        expect(lines.indexOf('ARG PATCH_WEEK=none'),
            inInclusiveRange(0, lines.indexWhere((l) => l.contains('chromium'))),
            reason: file);
      }
      for (final service in [
        'luma-sync renderer',
        'caddy',
        'agent-runner',
        'arena-browser',
      ]) {
        expect(watcher, contains('build_fresh $service'));
      }
    });

    test('relays wiki requests without following planted symlinks', () {
      expect(watcher, contains(r'write_to "$WIKI_CHECKOUT/$flag" date -Is'));
      expect(RegExp(r'^\s*relay_wiki_requests$', multiLine: true)
          .hasMatch(watcher), isTrue);
    });
  });

  test('harden-ssh.sh allows keys only, and refuses to lock the owner out',
      () {
    final script = File('harden-ssh.sh').readAsStringSync();
    for (final setting in [
      'PasswordAuthentication no',
      'KbdInteractiveAuthentication no',
      'AuthenticationMethods publickey',
      'PermitRootLogin no',
      r'AllowUsers $user',
    ]) {
      expect(script, contains('\n$setting\n'));
    }
    expect(script, contains('has no SSH key in it'));
    expect(script, contains(r'if ! "$SSHD" -t; then'));
  });

  test('the data directory and secret key are closed to other accounts',
      () async {
    final dir = await Directory.systemTemp.createTemp('luma_host_boundary_');
    addTearDown(() => dir.delete(recursive: true));
    await Store.open(dir.path);

    expect((await dir.stat()).mode & 0x1ff, 0x1c0);
    expect((await File('${dir.path}/secret.key').stat()).mode & 0x1ff, 0x180);
  }, skip: Platform.isWindows ? 'POSIX permissions' : false);
}
