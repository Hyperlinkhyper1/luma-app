import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';

import '../../profiles/luma_profiles.dart';
import '../../l10n/current_l.dart';
import '../../features/plugins/installed/homescreen_editor/native/windows_desktop.dart'
    show giveWindowsTaskbarBack;
import '../../features/plugins/installed/audio_tools/default_microphone.dart'
    show giveDefaultMicrophoneBack;
import 'app_version.dart';

/// A newer release found on GitHub, ready to be applied.
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.tagName,
    required this.notes,
    required this.downloadUrl,
    required this.assetName,
    this.expectedSha256,
    this.assetReady = true,
  });

  final String version;
  final String tagName;
  final String notes;
  final String downloadUrl;
  final String assetName;

  /// Lowercase hex SHA-256 digest reported for the release asset (from the
  /// signed release manifest or GitHub's asset digest field). Verified before
  /// the downloaded installer is ever launched.
  final String? expectedSha256;

  /// False when a newer release exists but the installer/APK for this
  /// platform hasn't been attached to it yet — the release is published but
  /// its per-platform build job is still running (or failed). Callers must
  /// treat this as "a newer version exists but can't be installed right now",
  /// which is very different from "you're already up to date".
  final bool assetReady;
}

/// Checks GitHub Releases for a newer build and downloads the right asset for
/// the running platform.
///
/// On Windows this can update fully silently: luma installs per-user (to
/// `%LOCALAPPDATA%\Programs\luma`, see `windows/installer/luma.iss`), so the
/// installer needs no admin rights and `luma-setup.exe /VERYSILENT` closes
/// the running app, overwrites its files, and relaunches it on its own.
///
/// On Android there is no silent-install path — Android always shows its own
/// package-installer confirmation before applying an APK, sideloaded or not.
/// [applyUpdate] downloads the APK and hands it to that system installer;
/// the user still has to tap "Install" themselves.
class UpdateService {
  UpdateService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const _apiBase = 'https://api.github.com';

  /// Base64-encoded 32-byte Ed25519 public key pinned at build time via
  /// `--dart-define=UPDATE_SIGNING_PUBLIC_KEY=...`. When non-empty, updates
  /// require a valid Ed25519 signature over the release manifest covering
  /// `(tagName, assetName, sha256)`.
  static const String signingPublicKeyBase64 = String.fromEnvironment(
    'UPDATE_SIGNING_PUBLIC_KEY',
  );

  /// Verifies an Ed25519 signature over a canonical release manifest payload.
  @visibleForTesting
  static Future<bool> verifyManifestSignature({
    required List<int> manifestBytes,
    required List<int> signatureBytes,
    required String publicKeyBase64,
  }) async {
    try {
      final pubBytes = base64Decode(publicKeyBase64.trim());
      if (pubBytes.length != 32 || signatureBytes.length != 64) return false;
      final algorithm = Ed25519();
      return algorithm.verify(
        manifestBytes,
        signature: Signature(
          signatureBytes,
          publicKey: SimplePublicKey(pubBytes, type: KeyPairType.ed25519),
        ),
      );
    } catch (_) {
      return false;
    }
  }

  static String? _parseSha256Digest(Object? raw) {
    if (raw is! String) return null;
    final match = RegExp(
      r'^(?:sha256:)?([0-9a-fA-F]{64})$',
    ).firstMatch(raw.trim());
    return match?.group(1)?.toLowerCase();
  }

  /// A short, human-readable reason the last download/install attempt failed,
  /// surfaced to the user instead of a generic "try again" so a persistent
  /// problem (no network, blocked install source, …) is actionable. Null
  /// until something fails.
  String? lastError;

  /// Whether the last [checkForUpdate] got no usable answer. Its null then
  /// means "unknown", not "up to date".
  bool checkFailed = false;

  static const _downloadDirPrefix = 'luma-update-';

  /// Age past which a download folder can't belong to an install that is
  /// still waiting to run.
  static const _abandonedAfter = Duration(hours: 1);

  /// Deletes the installers earlier updates left in the temp folder. Call
  /// once per launch; never throws.
  static Future<void> cleanUpOldDownloads() async {
    if (!AppVersion.isReleaseBuild ||
        !(Platform.isWindows || Platform.isAndroid)) {
      return;
    }
    try {
      await deleteFinishedDownloads(
        await getTemporaryDirectory(),
        currentVersion: AppVersion.current,
      );
    } catch (e, st) {
      await _logError('cleanUpOldDownloads', e, st);
    }
  }

  /// Deletes every download folder in [temp] that is done with: either its
  /// version is the running one or older, or it is past [_abandonedAfter].
  /// A recent folder for a newer version is kept, because its installer may
  /// be about to start.
  ///
  /// The installer relaunches luma just before it exits itself, so Windows
  /// can still hold its file here; locked folders are retried [attempts]
  /// times, [retryDelay] apart, then left for the next launch.
  @visibleForTesting
  static Future<void> deleteFinishedDownloads(
    Directory temp, {
    required String currentVersion,
    int attempts = 6,
    Duration retryDelay = const Duration(seconds: 5),
  }) async {
    final cutoff = DateTime.now().subtract(_abandonedAfter);
    var pending = <Directory>[];
    await for (final entry in temp.list(followLinks: false)) {
      if (entry is! Directory) continue;
      final name = entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      if (!name.startsWith(_downloadDirPrefix)) continue;
      final version = RegExp(
        r'^([0-9]+(?:\.[0-9]+)+)-',
      ).firstMatch(name.substring(_downloadDirPrefix.length))?.group(1);
      final installed =
          version != null && AppVersion.compare(version, currentVersion) <= 0;
      if (installed || (await entry.stat()).modified.isBefore(cutoff)) {
        pending.add(entry);
      }
    }
    for (var attempt = 1; pending.isNotEmpty; attempt++) {
      final locked = <Directory>[];
      for (final dir in pending) {
        if (!await _deleteDownload(dir)) locked.add(dir);
      }
      pending = locked;
      if (pending.isEmpty || attempt >= attempts) return;
      await Future<void>.delayed(retryDelay);
    }
  }

  static Future<bool> _deleteDownload(Directory dir) async {
    try {
      await dir.delete(recursive: true);
      return true;
    } on FileSystemException {
      return !await dir.exists();
    }
  }

  @visibleForTesting
  static Future<String> writeWindowsInstallerLauncher(
    String installerPath, {
    required int appPid,
    required String appExePath,
  }) async {
    final installer = File(installerPath);
    final installerName = installer.uri.pathSegments.last;
    if (!RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]*$').hasMatch(installerName)) {
      throw const FormatException('Invalid installer filename.');
    }
    if (appExePath.contains('"') ||
        RegExp(r'[\x00-\x1F\x7F]').hasMatch(appExePath)) {
      throw const FormatException('Invalid app path.');
    }
    final launcher = File(
      '${installer.parent.path}${Platform.pathSeparator}launch-update.vbs',
    );
    // Waits for this process to really be gone before the installer starts,
    // and kills it (plus any other luma.exe from the same install) if it
    // outlives `exit(0)`. Any luma.exe still alive when the installer starts
    // costs a ~30s Restart Manager shutdown with nothing on screen, and
    // reopening luma inside that window locks its files and rolls the whole
    // install back. install.log next to the installer records every attempt.
    await launcher.writeAsString(
      'Set shell = CreateObject("WScript.Shell")\r\n'
      'Set wmi = GetObject("winmgmts:\\\\.\\root\\cimv2")\r\n'
      'WScript.Sleep 500\r\n'
      'For i = 1 To 40\r\n'
      '  If wmi.ExecQuery("SELECT ProcessId FROM Win32_Process '
      'WHERE ProcessId = $appPid").Count = 0 Then Exit For\r\n'
      '  WScript.Sleep 250\r\n'
      'Next\r\n'
      'killed = False\r\n'
      'For Each p In wmi.ExecQuery("SELECT * FROM Win32_Process '
      'WHERE Name = \'luma.exe\'")\r\n'
      '  If LCase(p.ExecutablePath & "") = LCase("$appExePath") Then\r\n'
      '    p.Terminate\r\n'
      '    killed = True\r\n'
      '  End If\r\n'
      'Next\r\n'
      'If killed Then WScript.Sleep 1000\r\n'
      'shell.CurrentDirectory = '
      'CreateObject("Scripting.FileSystemObject").'
      'GetParentFolderName(WScript.ScriptFullName)\r\n'
      'shell.Run Chr(34) & "$installerName" & Chr(34) & '
      '" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART '
      '/FORCECLOSEAPPLICATIONS /LOG=install.log", 0, False\r\n',
      flush: true,
    );
    return launcher.path;
  }

  /// Returns update details if the latest published release is newer than the
  /// running build, otherwise null. Never throws — network/parse failures
  /// return null too, and set [checkFailed].
  Future<UpdateInfo?> checkForUpdate() async {
    if (!AppVersion.isReleaseBuild ||
        !(Platform.isWindows || Platform.isAndroid)) {
      return null;
    }
    return fetchLatest(AppVersion.current);
  }

  @visibleForTesting
  Future<UpdateInfo?> fetchLatest(String currentVersion) async {
    checkFailed = false;
    try {
      final uri = Uri.parse(
        '$_apiBase/repos/${AppVersion.repoOwner}/${AppVersion.repoName}/releases/latest',
      );
      final res = await _client
          .get(
            uri,
            headers: const {
              'Accept': 'application/vnd.github+json',
              'X-GitHub-Api-Version': '2022-11-28',
            },
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) {
        throw HttpException('HTTP ${res.statusCode}');
      }

      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (json['draft'] == true || json['prerelease'] == true) return null;

      final tag = (json['tag_name'] as String?)?.trim() ?? '';
      if (tag.isEmpty) return null;
      if (AppVersion.compare(tag, currentVersion) <= 0) return null;

      final version = tag.replaceFirst(RegExp(r'^[vV]'), '');
      final notes = (json['body'] as String?)?.trim() ?? '';

      final assets = (json['assets'] as List?) ?? const [];
      final wanted = pickAssetName(<String>[
        for (final a in assets)
          if (a is Map<String, dynamic> && a['name'] is String)
            a['name'] as String,
      ]);
      Map<String, dynamic>? installerAsset;
      for (final a in assets) {
        if (a is Map<String, dynamic> && a['name'] == wanted) {
          installerAsset = a;
          break;
        }
      }
      // A newer release exists but its installer for this platform isn't
      // attached yet (the build job is still running or failed). Report it as
      // "not ready" rather than null, so the UI doesn't wrongly claim the app
      // is already up to date when it plainly isn't.
      if (installerAsset == null) {
        return UpdateInfo(
          version: version,
          tagName: tag,
          notes: notes,
          downloadUrl: '',
          assetName: '',
          assetReady: false,
        );
      }

      return UpdateInfo(
        version: version,
        tagName: tag,
        notes: notes,
        downloadUrl: installerAsset['browser_download_url'] as String,
        assetName: installerAsset['name'] as String,
        expectedSha256: _parseSha256Digest(installerAsset['digest']),
      );
    } catch (e, st) {
      checkFailed = true;
      await _logError('checkForUpdate', e, st);
      return null;
    }
  }

  /// The ABI-specific APK suffixes an [abi] can run, best first.
  ///
  /// CI publishes one APK per ABI (`--split-per-abi`) rather than a single
  /// universal one, because a universal APK carries every ABI's copy of every
  /// native library — the engine, `libapp.so`, ONNX Runtime, ML Kit — stored
  /// uncompressed so the installer can mmap them. That is what made the
  /// universal APK ~240 MB against a 20 MB Windows installer, with the phone
  /// downloading three ABIs to use one. A 64-bit ARM phone can also run the
  /// 32-bit build, so that stays as a fallback; the reverse isn't true.
  static List<String> _abiSuffixes(Abi abi) {
    if (abi == Abi.androidArm64) {
      return const ['-arm64-v8a.apk', '-armeabi-v7a.apk'];
    }
    if (abi == Abi.androidArm) return const ['-armeabi-v7a.apk'];
    if (abi == Abi.androidX64) return const ['-x86_64.apk'];
    if (abi == Abi.androidIA32) return const ['-x86.apk', '-x86_64.apk'];
    return const [];
  }

  /// Every ABI suffix CI can produce — used to tell an ABI-specific APK apart
  /// from a universal one when falling back.
  static const _allAbiSuffixes = [
    '-arm64-v8a.apk',
    '-armeabi-v7a.apk',
    '-x86_64.apk',
    '-x86.apk',
  ];

  /// Chooses which release asset to download for [abi] (the running device by
  /// default), or null when the release has nothing installable attached.
  ///
  /// On Android this prefers the APK built for this device's ABI and falls
  /// back to a universal APK — what releases before the split contained, and
  /// what a hand-built release might still be — so an older release still
  /// updates rather than reporting itself as unavailable.
  @visibleForTesting
  static String? pickAssetName(List<String> assetNames, {Abi? abi}) {
    final target = abi ?? Abi.current();
    final abiSuffixes = _abiSuffixes(target);
    if (abiSuffixes.isEmpty) {
      for (final name in assetNames) {
        if (name.toLowerCase().endsWith('setup.exe')) return name;
      }
      return null;
    }

    final apks = [
      for (final name in assetNames)
        if (name.toLowerCase().endsWith('.apk')) name,
    ];
    for (final suffix in abiSuffixes) {
      for (final name in apks) {
        if (name.toLowerCase().endsWith(suffix)) return name;
      }
    }
    for (final name in apks) {
      final lower = name.toLowerCase();
      if (!_allAbiSuffixes.any(lower.endsWith)) return name;
    }
    return null;
  }

  /// Downloads the installer/APK and hands it to the platform installer.
  ///
  /// On Windows this calls [exit] and does not return on success — the
  /// installer closes this process, updates the files, and relaunches the
  /// app on its own. On Android it returns after opening the system
  /// installer's confirmation screen; this process keeps running until the
  /// user taps "Install" there. Returns false if anything fails before the
  /// hand-off.
  Future<bool> applyUpdate(
    UpdateInfo info, {
    void Function(double progress)? onProgress,
  }) async {
    final installerPath = await downloadInstaller(info, onProgress: onProgress);
    if (installerPath == null) return false;
    if (!await launchInstaller(installerPath)) return false;
    if (Platform.isWindows) {
      giveWindowsTaskbarBack();
      await giveDefaultMicrophoneBack();
      exit(0);
    }
    return true;
  }

  /// Downloads the installer to a temp file and returns its path, or null on
  /// failure. Split out from [applyUpdate] so callers can control exactly
  /// when the process actually exits (e.g. to hold a progress screen up for a
  /// minimum duration).
  Future<String?> downloadInstaller(
    UpdateInfo info, {
    void Function(double progress)? onProgress,
  }) async {
    Directory? dir;
    try {
      final uri = Uri.parse(info.downloadUrl);
      if (uri.scheme != 'https' ||
          uri.host != 'github.com' ||
          uri.userInfo.isNotEmpty ||
          uri.hasQuery ||
          uri.hasFragment ||
          uri.path !=
              '/${AppVersion.repoOwner}/${AppVersion.repoName}/releases/download/${info.tagName}/${info.assetName}' ||
          !RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]*$').hasMatch(info.assetName) ||
          AppVersion.compare(info.tagName, AppVersion.current) <= 0) {
        throw const FormatException('Invalid update source or version.');
      }
      // Use the app's own temp directory rather than [Directory.systemTemp]:
      // on Android the system installer is handed the file through
      // open_file's FileProvider, which only exposes app-owned paths (cache /
      // files dirs). A raw systemTemp path there can't be shared and the
      // hand-off fails with a permission error.
      // The version in the name lets [deleteFinishedDownloads] recognise the
      // folder as installed once the new build is running.
      final version = info.version.replaceAll(RegExp(r'[^0-9.]'), '');
      dir = await (await getTemporaryDirectory()).createTemp(
        '$_downloadDirPrefix$version-',
      );
      final installerPath = '${dir.path}/${info.assetName}';
      String? requiredSha256 = info.expectedSha256;
      if (signingPublicKeyBase64.isNotEmpty) {
        requiredSha256 = await _verifySignedReleaseManifest(info);
        if (requiredSha256 == null) {
          throw const FormatException(
            'Release signature verification failed.',
          );
        }
      }
      final actualSha256 = await _download(
        info.downloadUrl,
        installerPath,
        onProgress,
      );
      if (actualSha256 == null) {
        await _deleteDownload(dir);
        return null;
      }
      if (requiredSha256 == null || actualSha256 != requiredSha256) {
        throw const FormatException(
          'Installer SHA-256 digest missing or mismatch.',
        );
      }
      return installerPath;
    } catch (e, st) {
      lastError = currentL.updateDownloadFailed;
      await _logError('downloadInstaller', e, st);
      if (dir != null) await _deleteDownload(dir);
      return null;
    }
  }

  /// Launches the downloaded installer. On Windows this runs silently and
  /// does not exit the process — callers must do that themselves once ready.
  /// On Android it opens the system package-installer's confirmation screen
  /// (via [OpenFile], which wraps the APK in a `content://` URI through a
  /// FileProvider — Android refuses a raw `file://` path here). Returns false
  /// (and logs) if the OS refuses to start it (e.g. blocked by SmartScreen/AV
  /// on Windows).
  Future<bool> launchInstaller(String installerPath) async {
    try {
      if (Platform.isAndroid) {
        final result = await OpenFile.open(
          installerPath,
          type: 'application/vnd.android.package-archive',
        );
        if (result.type != ResultType.done) {
          lastError = result.type == ResultType.permissionDenied
              ? currentL.updateAndroidBlocked
              : currentL.updateOpenInstallerFailed(result.message);
          await _logError('launchInstaller', lastError!);
        }
        return result.type == ResultType.done;
      }

      // /VERYSILENT: no UI. /SUPPRESSMSGBOXES: no prompts. /NORESTART: never
      // reboot.
      //
      // Routed through a launcher that waits for this process to exit (see
      // [writeWindowsInstallerLauncher]) rather than starting the installer
      // directly: CloseApplications (in the .iss) asks
      // RestartManager to close the still-running luma.exe cooperatively
      // (WM_QUERYENDSESSION) before copying files, but Flutter's Windows
      // runner never answers that message. Confirmed on a real device —
      // when the installer is launched while luma.exe is still alive,
      // RestartManager waits its full ~30s timeout, gives up, and
      // /VERYSILENT's suppressed "couldn't close applications" prompt
      // defaults to Abort, which rolls back the *entire* install. The
      // caller's own `exit(0)` moments later doesn't help — by the time it
      // runs, RestartManager's wait loop is usually already committed to
      // failing. Waiting a couple of seconds here for this process to have
      // actually exited before the installer even starts means
      // RestartManager finds nothing to close at all (confirmed on the
      // same device: installing with luma.exe already closed completes in
      // under two seconds).
      // Keep the delay and command in a windowless script. Passing a compound
      // command to cmd.exe makes Dart escape its nested quotes, which cmd.exe
      // treats literally, while launching cmd.exe also opens a terminal.
      final launcherPath = await writeWindowsInstallerLauncher(
        installerPath,
        appPid: pid,
        appExePath: Platform.resolvedExecutable,
      );
      final systemRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
      final wscript = '$systemRoot\\System32\\wscript.exe';
      await Process.start(wscript, [
        launcherPath,
      ], mode: ProcessStartMode.detached);
      return true;
    } catch (e, st) {
      lastError = currentL.updateStartInstallerFailed('$e');
      await _logError('launchInstaller', e, st);
      return false;
    }
  }

  Future<String?> _verifySignedReleaseManifest(UpdateInfo info) async {
    final base =
        'https://github.com/${AppVersion.repoOwner}/${AppVersion.repoName}'
        '/releases/download/${info.tagName}';
    final manifestRes = await _installerResponse(
      Uri.parse('$base/luma-release-manifest.json'),
    );
    if (manifestRes.statusCode != 200) {
      await manifestRes.stream.drain<void>();
      return null;
    }
    final manifestBytes = await _readBounded(manifestRes, maxBytes: 256 * 1024);
    final sigRes = await _installerResponse(
      Uri.parse('$base/luma-release-manifest.json.sig'),
    );
    if (sigRes.statusCode != 200) {
      await sigRes.stream.drain<void>();
      return null;
    }
    final sigRaw = await _readBounded(sigRes, maxBytes: 1024);
    final sigBytes = sigRaw.length == 64
        ? sigRaw
        : base64Decode(utf8.decode(sigRaw).trim());
    final valid = await verifyManifestSignature(
      manifestBytes: manifestBytes,
      signatureBytes: sigBytes,
      publicKeyBase64: signingPublicKeyBase64,
    );
    if (!valid) return null;
    final decoded = jsonDecode(utf8.decode(manifestBytes));
    if (decoded is! Map<String, dynamic> || decoded['tag'] != info.tagName) {
      return null;
    }
    final assets = decoded['assets'];
    if (assets is! Map) return null;
    return _parseSha256Digest(assets[info.assetName]);
  }

  Future<List<int>> _readBounded(
    http.StreamedResponse response, {
    required int maxBytes,
  }) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 20),
    )) {
      builder.add(chunk);
      if (builder.length > maxBytes) {
        throw const FormatException('Release metadata exceeds size limit.');
      }
    }
    return builder.takeBytes();
  }

  /// Streams the response body straight to [destPath] rather than buffering
  /// it in a `List<int>` first, computing its SHA-256 digest on the fly.
  Future<String?> _download(
    String url,
    String destPath,
    void Function(double)? onProgress,
  ) async {
    final res = await _installerResponse(Uri.parse(url));
    if (res.statusCode != 200) {
      lastError = currentL.updateServerHttpError('${res.statusCode}');
      await _logError('download', 'HTTP ${res.statusCode} for $url');
      return null;
    }
    final total = res.contentLength ?? 0;
    const maxInstallerBytes = 512 * 1024 * 1024;
    if (total > maxInstallerBytes) {
      throw const FormatException('Installer exceeds the download size limit.');
    }
    var received = 0;
    var reported = -1;
    final file = File(destPath);
    final sink = file.openWrite();
    crypto.Digest? digest;
    final hashSink = crypto.sha256.startChunkedConversion(
      _SingleDigestSink((d) => digest = d),
    );
    try {
      await for (final chunk in res.stream.timeout(
        const Duration(seconds: 30),
      )) {
        received += chunk.length;
        if (received > maxInstallerBytes) {
          throw const FormatException(
            'Installer exceeds the download size limit.',
          );
        }
        sink.add(chunk);
        hashSink.add(chunk);
        if (total > 0) {
          final percent = received * 100 ~/ total;
          if (percent != reported) {
            reported = percent;
            onProgress?.call(received / total);
          }
        }
      }
      if (total > 0 && received != total) {
        throw const FormatException('Incomplete installer download.');
      }
      hashSink.close();
      await sink.flush();
      await sink.close();
    } catch (_) {
      await sink.close();
      if (await file.exists()) await file.delete();
      rethrow;
    }
    return digest?.toString().toLowerCase();
  }

  Future<http.StreamedResponse> _installerResponse(Uri uri) async {
    for (var redirects = 0; redirects <= 5; redirects++) {
      if (uri.scheme != 'https' ||
          uri.userInfo.isNotEmpty ||
          !const {
            'github.com',
            'release-assets.githubusercontent.com',
            'objects.githubusercontent.com',
          }.contains(uri.host)) {
        throw const FormatException('Untrusted installer redirect.');
      }
      final request = http.Request('GET', uri)..followRedirects = false;
      final response = await _client
          .send(request)
          .timeout(const Duration(seconds: 15));
      if (!const {301, 302, 303, 307, 308}.contains(response.statusCode)) {
        return response;
      }
      final location = response.headers['location'];
      await response.stream.listen((_) {}).cancel();
      if (location == null) {
        throw const FormatException('Invalid installer redirect.');
      }
      uri = uri.resolve(location);
    }
    throw const FormatException('Too many installer redirects.');
  }

  /// Appends a timestamped line to `update.log` in the app's support
  /// directory so update failures — normally swallowed so a bad network
  /// doesn't crash the app — are still diagnosable after the fact.
  static Future<void> _logError(
    String context,
    Object error, [
    StackTrace? stackTrace,
  ]) async {
    try {
      final dir = await getSharedSupportDirectory();
      final file = File('${dir.path}/update.log');
      final line = StringBuffer()
        ..writeln(
          '${DateTime.now().toIso8601String()} [$context] ${error.runtimeType}',
        );
      await file.writeAsString(
        line.toString(),
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {
      // Logging must never throw back into the update flow.
    }
  }
}

class _SingleDigestSink implements Sink<crypto.Digest> {
  _SingleDigestSink(this._onDigest);
  final void Function(crypto.Digest) _onDigest;

  @override
  void add(crypto.Digest data) => _onDigest(data);

  @override
  void close() {}
}
