import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../security/guarded_download.dart';
import 'code_models.dart';

/// Probe snapshot for one coding backend.
@immutable
class CodeBackendStatus {
  const CodeBackendStatus({
    required this.backend,
    required this.installed,
    required this.authenticated,
    this.executablePath,
    this.version,
    this.detail,
  });

  final CodeBackendKind backend;
  final bool installed;
  final bool authenticated;
  final String? executablePath;
  final String? version;
  final String? detail;

  bool get ready => installed && authenticated;
}

/// Manages detecting, signing in to, and downloading the headless coding CLIs:
/// - Claude CLI (`claude`) for Claude accounts
/// - Codex CLI (`codex`) for Codex accounts
/// - OpenCode (`opencode`) open-source harness for bring-your-own API keys
class CodeHarnessManager {
  CodeHarnessManager({http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  final http.Client _http;

  static const openCodeReleasesApi =
      'https://api.github.com/repos/anomalyco/opencode/releases/latest';

  static bool get isDesktopSupported =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  /// Directory where Luma stores the managed OpenCode binary and config.
  Future<Directory> openCodeDir() async {
    final support = await getApplicationSupportDirectory();
    return Directory(p.join(support.path, 'code_harness', 'opencode'));
  }

  static const _maxOpenCodeArchiveBytes = 256 * 1024 * 1024;
  static const _allowedReleaseHosts = {
    'github.com',
    'objects.githubusercontent.com',
    'release-assets.githubusercontent.com',
  };

  /// Path to the managed OpenCode config file (`opencode.json`).
  Future<File> ensureOpenCodeConfig({
    bool autoApproveEdits = false,
    bool autoApproveCommands = false,
    Directory? directory,
  }) async {
    final dir = directory ?? await openCodeDir();
    await dir.create(recursive: true);
    final configFile = File(p.join(dir.path, 'opencode.json'));
    String mode(bool allowed) => allowed ? 'allow' : 'deny';
    final config = {
      r'$schema': 'https://opencode.ai/config.json',
      'autoupdate': false,
      'share': 'disabled',
      'permission': {
        'edit': mode(autoApproveEdits),
        'bash': mode(autoApproveCommands),
        'webfetch': mode(autoApproveCommands),
      },
    };
    await configFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert(config),
      flush: true,
    );
    return configFile;
  }

  /// Probes all three backends in parallel.
  Future<Map<CodeBackendKind, CodeBackendStatus>> probeAll({
    bool hasApiKey = false,
  }) async {
    if (!isDesktopSupported) {
      return {
        for (final kind in CodeBackendKind.values)
          kind: CodeBackendStatus(
            backend: kind,
            installed: false,
            authenticated: false,
            detail: 'Desktop OS required to run local coding CLIs.',
          ),
      };
    }
    final results = await Future.wait([
      probeClaude(),
      probeCodex(),
      probeOpenCode(hasApiKey: hasApiKey),
    ]);
    return {for (final status in results) status.backend: status};
  }

  Future<CodeBackendStatus> probeClaude() async {
    final exe = await _findExecutable('claude', extraCandidates: _claudePaths());
    if (exe == null) {
      return const CodeBackendStatus(
        backend: CodeBackendKind.claudeCli,
        installed: false,
        authenticated: false,
        detail: 'Claude CLI not found on PATH.',
      );
    }
    final version = await _readVersion(exe);
    final authed = await _checkClaudeAuth(exe);
    return CodeBackendStatus(
      backend: CodeBackendKind.claudeCli,
      installed: true,
      authenticated: authed,
      executablePath: exe,
      version: version,
      detail: authed
          ? 'Signed in to Claude account'
          : 'Installed — sign in with your Claude account to run.',
    );
  }

  Future<CodeBackendStatus> probeCodex() async {
    final exe = await _findExecutable('codex', extraCandidates: _codexPaths());
    if (exe == null) {
      return const CodeBackendStatus(
        backend: CodeBackendKind.codexCli,
        installed: false,
        authenticated: false,
        detail: 'Codex CLI not found on PATH.',
      );
    }
    final version = await _readVersion(exe);
    final authed = await _checkCodexAuth(exe);
    return CodeBackendStatus(
      backend: CodeBackendKind.codexCli,
      installed: true,
      authenticated: authed,
      executablePath: exe,
      version: version,
      detail: authed
          ? 'Signed in to Codex account'
          : 'Installed — sign in with your Codex account to run.',
    );
  }

  Future<CodeBackendStatus> probeOpenCode({required bool hasApiKey}) async {
    final managed = await _managedOpenCodePath();
    String? exe;
    if (managed != null && await File(managed).exists()) {
      exe = managed;
    } else {
      exe = await _findExecutable('opencode', extraCandidates: _openCodePaths());
    }
    if (exe == null) {
      return CodeBackendStatus(
        backend: CodeBackendKind.apiKey,
        installed: false,
        authenticated: hasApiKey,
        detail: hasApiKey
            ? 'API key saved — OpenCode harness will download automatically.'
            : 'Add an API key and download the OpenCode open-source harness.',
      );
    }
    final version = await _readVersion(exe);
    return CodeBackendStatus(
      backend: CodeBackendKind.apiKey,
      installed: true,
      authenticated: hasApiKey,
      executablePath: exe,
      version: version,
      detail: hasApiKey
          ? 'OpenCode harness ready with your API key'
          : 'OpenCode harness installed — add an API key to run.',
    );
  }

  /// Resolves the executable path for [backend], or null if not installed.
  Future<String?> resolveExecutable(CodeBackendKind backend) async {
    return switch (backend) {
      CodeBackendKind.claudeCli => _findExecutable(
        'claude',
        extraCandidates: _claudePaths(),
      ),
      CodeBackendKind.codexCli => _findExecutable(
        'codex',
        extraCandidates: _codexPaths(),
      ),
      CodeBackendKind.apiKey => () async {
        final managed = await _managedOpenCodePath();
        if (managed != null && await File(managed).exists()) return managed;
        return _findExecutable('opencode', extraCandidates: _openCodePaths());
      }(),
    };
  }

  /// Downloads the latest prebuilt OpenCode binary from GitHub Releases and
  /// extracts it into `<appSupportDir>/code_harness/opencode/`.
  Future<String> downloadOpenCode({
    void Function(double? progress, String status)? onProgress,
  }) async {
    if (!isDesktopSupported) {
      throw UnsupportedError('OpenCode download requires a desktop OS.');
    }
    onProgress?.call(null, 'Checking latest OpenCode release…');
    final releaseResp = await _http
        .get(
          Uri.parse(openCodeReleasesApi),
          headers: const {
            'Accept': 'application/vnd.github+json',
            'User-Agent': 'luma-app',
          },
        )
        .timeout(const Duration(seconds: 20));
    if (releaseResp.statusCode != 200) {
      throw HttpException(
        'GitHub Releases returned HTTP ${releaseResp.statusCode}.',
      );
    }
    final release = jsonDecode(releaseResp.body) as Map<String, Object?>;
    final tag = release['tag_name'] as String? ?? 'latest';
    final assets = (release['assets'] as List? ?? const [])
        .whereType<Map<String, Object?>>()
        .toList();

    final asset = pickOpenCodeAsset(
      assets,
      isWindows: Platform.isWindows,
      isMacOS: Platform.isMacOS,
      isLinux: Platform.isLinux,
      isArm64: _isArm64(),
    );
    if (asset == null) {
      throw StateError(
        'No prebuilt OpenCode release asset found for this platform.',
      );
    }
    final assetName = asset['name'] as String;
    final downloadUrl = asset['browser_download_url'] as String;
    final downloadUri = Uri.tryParse(downloadUrl);
    if (downloadUri == null ||
        downloadUri.scheme != 'https' ||
        !_allowedReleaseHosts.contains(downloadUri.host.toLowerCase())) {
      throw StateError('Refused OpenCode download from untrusted host.');
    }

    onProgress?.call(0.0, 'Downloading OpenCode $tag ($assetName)…');
    final bytes = await guardedDownload(
      downloadUri,
      maxBytes: _maxOpenCodeArchiveBytes,
      client: _http,
      onProgress: (received, total) {
        if (total != null && total > 0) {
          onProgress?.call(
            (received / total).clamp(0.0, 1.0),
            'Downloading OpenCode $tag (${(received / (1024 * 1024)).toStringAsFixed(1)} / ${(total / (1024 * 1024)).toStringAsFixed(1)} MB)…',
          );
        }
      },
    ).timeout(const Duration(minutes: 5));

    final expectedSha256 = await _expectedAssetSha256(
      asset: asset,
      assets: assets,
      assetName: assetName,
    );
    if (expectedSha256 == null) {
      throw StateError(
        'OpenCode release checksum could not be verified for $assetName.',
      );
    }
    final actual = sha256.convert(bytes).toString().toLowerCase();
    if (actual != expectedSha256) {
      throw StateError(
        'OpenCode checksum mismatch for $assetName (expected $expectedSha256, got $actual).',
      );
    }

    onProgress?.call(null, 'Extracting OpenCode…');
    final targetDir = await openCodeDir();
    await targetDir.create(recursive: true);

    final binaryName = Platform.isWindows ? 'opencode.exe' : 'opencode';
    final targetFile = File(p.join(targetDir.path, binaryName));
    final extracted = _extractBinaryFromArchive(
      bytes,
      assetName: assetName,
      binaryName: binaryName,
    );
    if (extracted == null) {
      throw StateError('Archive $assetName did not contain $binaryName.');
    }
    final part = File('${targetFile.path}.part');
    await part.writeAsBytes(extracted, flush: true);
    await part.rename(targetFile.path);
    if (!Platform.isWindows) {
      await Process.run('chmod', ['+x', targetFile.path]);
    }
    await ensureOpenCodeConfig();
    onProgress?.call(1.0, 'OpenCode $tag ready.');
    return targetFile.path;
  }

  Future<String?> _expectedAssetSha256({
    required Map<String, Object?> asset,
    required List<Map<String, Object?>> assets,
    required String assetName,
  }) async {
    final digest = asset['digest'];
    if (digest is String) {
      final match = RegExp(
        r'^sha256:([0-9a-fA-F]{64})$',
      ).firstMatch(digest.trim());
      if (match != null) return match.group(1)!.toLowerCase();
    }
    for (final candidate in assets) {
      final name = (candidate['name'] as String? ?? '').toLowerCase();
      if (name != 'checksums.txt' &&
          name != 'sha256sums' &&
          name != 'sha256sums.txt') {
        continue;
      }
      final url = candidate['browser_download_url'];
      final uri = url is String ? Uri.tryParse(url) : null;
      if (uri == null ||
          uri.scheme != 'https' ||
          !_allowedReleaseHosts.contains(uri.host.toLowerCase())) {
        continue;
      }
      try {
        final raw = await guardedDownload(
          uri,
          maxBytes: 1024 * 1024,
          client: _http,
        ).timeout(const Duration(seconds: 20));
        final text = utf8.decode(raw, allowMalformed: true);
        for (final line in const LineSplitter().convert(text)) {
          final m = RegExp(
            r'^([0-9a-fA-F]{64})\s+\*?(.+)$',
          ).firstMatch(line.trim());
          if (m != null && m.group(2)!.trim() == assetName) {
            return m.group(1)!.toLowerCase();
          }
        }
      } catch (_) {}
    }
    return null;
  }

  /// Selects the matching GitHub Release asset for the current OS/arch.
  @visibleForTesting
  static Map<String, Object?>? pickOpenCodeAsset(
    List<Map<String, Object?>> assets, {
    required bool isWindows,
    required bool isMacOS,
    required bool isLinux,
    required bool isArm64,
  }) {
    final osTag = isWindows
        ? 'windows'
        : isMacOS
        ? 'darwin'
        : isLinux
        ? 'linux'
        : '';
    if (osTag.isEmpty) return null;
    final archTag = isArm64 ? 'arm64' : 'x64';

    final candidates = <String>[
      'opencode-$osTag-$archTag.zip',
      'opencode-$osTag-$archTag.tar.gz',
      'opencode-$osTag-$archTag-baseline.zip',
      'opencode-$osTag-$archTag-baseline.tar.gz',
    ];
    for (final want in candidates) {
      for (final asset in assets) {
        final name = (asset['name'] as String? ?? '').toLowerCase();
        if (name == want) return asset;
      }
    }
    for (final asset in assets) {
      final name = (asset['name'] as String? ?? '').toLowerCase();
      if (name.contains(osTag) &&
          name.contains(archTag) &&
          !name.contains('musl') &&
          (name.endsWith('.zip') || name.endsWith('.tar.gz'))) {
        return asset;
      }
    }
    return null;
  }

  static Uint8List? _extractBinaryFromArchive(
    Uint8List archiveBytes, {
    required String assetName,
    required String binaryName,
  }) {
    final Archive archive;
    if (assetName.toLowerCase().endsWith('.zip')) {
      archive = ZipDecoder().decodeBytes(archiveBytes);
    } else if (assetName.toLowerCase().endsWith('.tar.gz') ||
        assetName.toLowerCase().endsWith('.tgz')) {
      final tarBytes = GZipDecoder().decodeBytes(archiveBytes);
      archive = TarDecoder().decodeBytes(tarBytes);
    } else {
      return null;
    }
    for (final entry in archive) {
      if (!entry.isFile || entry.isSymbolicLink) continue;
      if (entry.size > _maxOpenCodeArchiveBytes) {
        throw StateError('Archive entry exceeds maximum allowed size.');
      }
      final base = p.basename(entry.name).toLowerCase();
      if (base == binaryName.toLowerCase()) {
        final content = entry.content;
        if (content.length > _maxOpenCodeArchiveBytes) {
          throw StateError('Extracted binary exceeds maximum allowed size.');
        }
        return content;
      }
    }
    return null;
  }

  /// Resolves a Windows npm `.cmd`/`.bat` shim to a direct `node.exe` + script
  /// (or sibling `.exe`) invocation so processes never spawn `cmd.exe` with
  /// `runInShell: true`.
  static ({String executable, List<String> arguments}) resolveDirectInvocation(
    String executable,
    List<String> arguments, {
    bool? isWindowsOverride,
  }) {
    final isWindows = isWindowsOverride ?? Platform.isWindows;
    if (!isWindows || !_needsShell(executable)) {
      return (executable: executable, arguments: arguments);
    }
    final dir = p.dirname(executable);
    final stem = p.basenameWithoutExtension(executable);
    final siblingExe = p.join(dir, '$stem.exe');
    if (File(siblingExe).existsSync()) {
      return (executable: siblingExe, arguments: arguments);
    }
    final shimFile = File(executable);
    if (shimFile.existsSync()) {
      final content = shimFile.readAsStringSync();
      final match = RegExp(
        r'"%(?:dp0|~dp0)%\\([^"\r\n]+\.(?:js|mjs|cjs))"',
        caseSensitive: false,
      ).firstMatch(content);
      if (match != null) {
        final rel = match.group(1)!;
        final script = p.normalize(p.join(dir, rel));
        if (File(script).existsSync()) {
          final node = _findNodeExe(dir);
          if (node != null) {
            return (executable: node, arguments: [script, ...arguments]);
          }
        }
      }
    }
    throw StateError(
      'Refusing to execute batch shim "$executable" via cmd.exe shell. '
      'Install the native executable or ensure node.exe is available.',
    );
  }

  static String? _findNodeExe(String shimDir) {
    final candidates = <String>[
      p.join(shimDir, 'node.exe'),
      if (Platform.environment['ProgramFiles'] case final pf?)
        p.join(pf, 'nodejs', 'node.exe'),
      if (Platform.environment['ProgramFiles(x86)'] case final pf86?)
        p.join(pf86, 'nodejs', 'node.exe'),
      if (Platform.environment['LOCALAPPDATA'] case final local?)
        p.join(local, 'Programs', 'nodejs', 'node.exe'),
    ];
    for (final c in candidates) {
      if (File(c).existsSync()) return c;
    }
    final pathEnv = Platform.environment['PATH'] ?? '';
    for (final entry in pathEnv.split(';')) {
      final trimmed = entry.trim();
      if (trimmed.isEmpty) continue;
      final candidate = p.join(trimmed, 'node.exe');
      if (File(candidate).existsSync()) return candidate;
    }
    return null;
  }

  /// Launches the interactive OAuth sign-in flow for Claude CLI or Codex CLI.
  Future<ProcessResult> launchCliLogin(CodeBackendKind backend) async {
    final exe = await resolveExecutable(backend);
    if (exe == null) {
      throw StateError('${backend.label} is not installed yet.');
    }
    final args = switch (backend) {
      CodeBackendKind.claudeCli => const ['auth', 'login'],
      CodeBackendKind.codexCli => const ['login'],
      CodeBackendKind.apiKey => throw StateError('API Key mode uses an API key.'),
    };
    final resolved = resolveDirectInvocation(exe, args);
    return Process.run(
      resolved.executable,
      resolved.arguments,
      runInShell: false,
    ).timeout(const Duration(minutes: 5));
  }

  /// Installs Claude CLI or Codex CLI globally via npm.
  Future<ProcessResult> installCliViaNpm(CodeBackendKind backend) async {
    final pkg = switch (backend) {
      CodeBackendKind.claudeCli => '@anthropic-ai/claude-code',
      CodeBackendKind.codexCli => '@openai/codex',
      CodeBackendKind.apiKey => 'opencode-ai',
    };
    final npm = await _findExecutable('npm') ?? 'npm';
    final resolved = resolveDirectInvocation(npm, [
      'install',
      '-g',
      '--no-fund',
      '--no-audit',
      pkg,
    ]);
    return Process.run(
      resolved.executable,
      resolved.arguments,
      runInShell: false,
    ).timeout(const Duration(minutes: 5));
  }

  Future<String?> _managedOpenCodePath() async {
    try {
      final dir = await openCodeDir();
      final name = Platform.isWindows ? 'opencode.exe' : 'opencode';
      return p.join(dir.path, name);
    } catch (_) {
      return null;
    }
  }

  Future<String?> _findExecutable(
    String name, {
    List<String> extraCandidates = const [],
  }) async {
    try {
      final cmd = Platform.isWindows ? 'where' : 'which';
      final result = await Process.run(
        cmd,
        [name],
      ).timeout(const Duration(seconds: 5));
      if (result.exitCode == 0) {
        final lines = (result.stdout as String)
            .split(RegExp(r'\r?\n'))
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .toList();
        if (lines.isNotEmpty) {
          if (Platform.isWindows) {
            final exe = lines.where((l) => l.toLowerCase().endsWith('.exe'));
            if (exe.isNotEmpty) return exe.first;
            final cmd = lines.where((l) => l.toLowerCase().endsWith('.cmd'));
            if (cmd.isNotEmpty) return cmd.first;
            return lines.first;
          }
          return lines.first;
        }
      }
    } catch (_) {}
    for (final candidate in extraCandidates) {
      if (candidate.isNotEmpty && await File(candidate).exists()) {
        return candidate;
      }
    }
    return null;
  }

  Future<String?> _readVersion(String exe) async {
    try {
      final resolved = resolveDirectInvocation(exe, const ['--version']);
      final result = await Process.run(
        resolved.executable,
        resolved.arguments,
        runInShell: false,
      ).timeout(const Duration(seconds: 8));
      final out = '${result.stdout}\n${result.stderr}'.trim();
      if (out.isEmpty) return null;
      return out.split(RegExp(r'\r?\n')).first.trim();
    } catch (_) {
      return null;
    }
  }

  Future<bool> _checkClaudeAuth(String exe) async {
    final home = _homeDir();
    if (home != null) {
      for (final rel in const [
        '.claude/.credentials.json',
        '.claude/credentials.json',
      ]) {
        final f = File(p.join(home, rel));
        if (await f.exists() && await f.length() > 10) return true;
      }
    }
    try {
      final resolved = resolveDirectInvocation(exe, const ['auth', 'status']);
      final result = await Process.run(
        resolved.executable,
        resolved.arguments,
        runInShell: false,
      ).timeout(const Duration(seconds: 6));
      if (result.exitCode == 0) {
        final text = '${result.stdout} ${result.stderr}'.toLowerCase();
        if (text.contains('logged in') ||
            text.contains('"loggedin":true') ||
            text.contains('"loggedin": true')) {
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  Future<bool> _checkCodexAuth(String exe) async {
    final home = _homeDir();
    if (home != null) {
      final authFile = File(p.join(home, '.codex', 'auth.json'));
      if (await authFile.exists() && await authFile.length() > 10) {
        return true;
      }
    }
    try {
      final resolved = resolveDirectInvocation(exe, const ['login', 'status']);
      final result = await Process.run(
        resolved.executable,
        resolved.arguments,
        runInShell: false,
      ).timeout(const Duration(seconds: 6));
      if (result.exitCode == 0) {
        final text = '${result.stdout} ${result.stderr}'.toLowerCase();
        if (text.contains('logged in') || !text.contains('not logged in')) {
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  static bool _needsShell(String exe) {
    final lower = exe.toLowerCase();
    return lower.endsWith('.cmd') || lower.endsWith('.bat');
  }

  static String? _homeDir() =>
      Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];

  static List<String> _claudePaths() {
    final home = _homeDir();
    final appData = Platform.environment['APPDATA'];
    return [
      if (home != null && Platform.isWindows) ...[
        p.join(home, '.local', 'bin', 'claude.exe'),
        p.join(home, '.claude', 'local', 'claude.exe'),
      ],
      if (appData != null && Platform.isWindows)
        p.join(appData, 'npm', 'claude.cmd'),
      if (home != null && !Platform.isWindows) ...[
        p.join(home, '.local', 'bin', 'claude'),
        p.join(home, '.claude', 'local', 'claude'),
        '/usr/local/bin/claude',
        '/opt/homebrew/bin/claude',
      ],
    ];
  }

  static List<String> _codexPaths() {
    final home = _homeDir();
    final appData = Platform.environment['APPDATA'];
    return [
      if (home != null && Platform.isWindows)
        p.join(home, '.local', 'bin', 'codex.exe'),
      if (appData != null && Platform.isWindows)
        p.join(appData, 'npm', 'codex.cmd'),
      if (home != null && !Platform.isWindows) ...[
        p.join(home, '.local', 'bin', 'codex'),
        '/usr/local/bin/codex',
        '/opt/homebrew/bin/codex',
      ],
    ];
  }

  static List<String> _openCodePaths() {
    final home = _homeDir();
    final appData = Platform.environment['APPDATA'];
    return [
      if (home != null && Platform.isWindows) ...[
        p.join(home, '.opencode', 'bin', 'opencode.exe'),
        p.join(home, '.local', 'bin', 'opencode.exe'),
      ],
      if (appData != null && Platform.isWindows)
        p.join(appData, 'npm', 'opencode.cmd'),
      if (home != null && !Platform.isWindows) ...[
        p.join(home, '.opencode', 'bin', 'opencode'),
        p.join(home, '.local', 'bin', 'opencode'),
        '/usr/local/bin/opencode',
        '/opt/homebrew/bin/opencode',
      ],
    ];
  }

  static bool _isArm64() {
    final v = Platform.version.toLowerCase();
    if (v.contains('arm64') || v.contains('aarch64')) return true;
    final proc = (Platform.environment['PROCESSOR_ARCHITECTURE'] ?? '')
        .toLowerCase();
    return proc.contains('arm64');
  }

  void dispose() {
    _http.close();
  }
}
