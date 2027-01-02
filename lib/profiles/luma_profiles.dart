import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import '../l10n/current_l.dart';
import '../security/secure_secret_store.dart';
import '../sync/sync_api.dart';
import '../sync/sync_state.dart';

/// Keeps what every account has on this device apart.
///
/// A profile is a folder with its own databases, files and saved keys. Exactly
/// one is open while luma runs: [open] points `getApplicationSupportDirectory`
/// at it before anything else starts, so every feature lands in the right
/// folder without knowing about profiles. Changing profile therefore always
/// takes a restart.
///
/// The first profile is the app support folder itself, which is where all data
/// was before there were profiles, so nothing had to move. The others are in
/// [folderName] inside it. The account a profile belongs to is in a file in
/// the profile; one without an owner is what luma shows when nobody is signed
/// in, and the next account that has no profile here yet takes it over.
class LumaProfiles {
  LumaProfiles._(this._paths, this.root);

  /// The open profiles of this process, or null in tests.
  static LumaProfiles? instance;

  static const folderName = 'luma_profiles';

  /// MainActivity.kt reads this file too, for the web views' own storage.
  static const _pointerName = 'luma_profiles.json';
  static const _ownerName = 'luma_profile.json';
  static const _handover = 'profile.handover';

  /// An owner that could not be read. Nobody can claim such a profile.
  static const _unknownOwner = '?';

  final PathProviderPlatform _paths;
  final Directory root;
  String _id = '';

  /// Closes luma and starts it again. Set once the app is running.
  Future<void> Function()? restart;

  Directory get directory => _directoryOf(_id);

  bool get isFirst => _id.isEmpty;

  Directory _directoryOf(String id) => id.isEmpty
      ? root
      : Directory([root.path, folderName, id].join(Platform.pathSeparator));

  /// Opens the profile that was open last. With [finishSwitch], which only the
  /// main window may pass, a sign-in that asked for another one is completed.
  static Future<LumaProfiles> open({bool finishSwitch = false}) async {
    final current = PathProviderPlatform.instance;
    final paths = current is _ProfilePaths ? current.profiles._paths : current;
    final path = await paths.getApplicationSupportPath();
    if (path == null) {
      throw MissingPlatformDirectoryException('No application support folder');
    }
    final profiles = LumaProfiles._(paths, Directory(path));
    final pointer = await profiles._readPointer();
    profiles._use(pointer.active);
    PathProviderPlatform.instance = _ProfilePaths(profiles);
    if (finishSwitch && pointer.next != null) {
      await profiles._finishSwitch(pointer.active, pointer.next!);
    }
    return instance = profiles;
  }

  void _use(String id) {
    _id = id;
    SecureSecretStore.profile = id;
  }

  // ---- Which profile is open -------------------------------------------------

  File get _pointer =>
      File('${root.path}${Platform.pathSeparator}$_pointerName');

  Future<({String active, String? next})> _readPointer() async {
    try {
      if (!await _pointer.exists()) {
        final folder = Directory(
          '${root.path}${Platform.pathSeparator}$folderName',
        );
        if (!await folder.exists()) return (active: '', next: null);
      } else {
        final json = jsonDecode(await _pointer.readAsString()) as Map;
        final active = json['active'] as String;
        final next = json['next'] as String?;
        if (await _exists(active)) {
          return (
            active: active,
            next: next != null && await _exists(next) ? next : null,
          );
        }
      }
    } catch (e) {
      debugPrint('Could not read which profile was open: $e');
    }
    // Opening a guess could show one person's data to another.
    final guest = await _guest();
    await _writePointer(guest);
    return (active: guest, next: null);
  }

  Future<bool> _exists(String id) async =>
      id.isEmpty ||
      (RegExp(r'^[a-f0-9]{16}$').hasMatch(id) &&
          await _directoryOf(id).exists());

  Future<void> _writePointer(String active, {String? next}) =>
      _replace(_pointer, {'active': active, 'next': ?next});

  static Future<void> _replace(File file, Map<String, Object?> json) async {
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(json), flush: true);
    await tmp.rename(file.path);
  }

  // ---- Owners ------------------------------------------------------------------

  static String ownerKey(String serverUrl, String email) => sha256
      .convert(
        utf8.encode(
          '${SyncApi.canonicalizeSavedServerUrl(serverUrl)}'
          '|${email.trim().toLowerCase()}',
        ),
      )
      .toString();

  File _ownerFile(String id) =>
      File('${_directoryOf(id).path}${Platform.pathSeparator}$_ownerName');

  Future<String?> _ownerOf(String id) async {
    final file = _ownerFile(id);
    if (!await file.exists()) return null;
    try {
      return (jsonDecode(await file.readAsString()) as Map)['owner'] as String;
    } catch (_) {
      return _unknownOwner;
    }
  }

  Future<String?> owner() => _ownerOf(_id);

  Future<List<String>> _all() async {
    final folder = Directory(
      '${root.path}${Platform.pathSeparator}$folderName',
    );
    final ids = [''];
    if (await folder.exists()) {
      await for (final entry in folder.list(followLinks: false)) {
        final id = entry.path.split(Platform.pathSeparator).last;
        if (entry is Directory && await _exists(id)) ids.add(id);
      }
    }
    return ids;
  }

  Future<String?> _find(String? owner) async {
    for (final id in await _all()) {
      if (await _ownerOf(id) == owner) return id;
    }
    return null;
  }

  Future<String> _create(String? owner) async {
    final random = Random.secure();
    final id = [
      for (var i = 0; i < 8; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    await _directoryOf(id).create(recursive: true);
    if (owner != null) await _replace(_ownerFile(id), {'owner': owner});
    return id;
  }

  Future<String> _guest() async => await _find(null) ?? await _create(null);

  /// Whether the account [key] may use the open profile. It may when it is
  /// the owner already, and it becomes the owner when there is none and it
  /// has no profile on this device yet.
  Future<bool> claim(String key) async {
    final owner = await _ownerOf(_id);
    if (owner == key) return true;
    if (owner != null || await _find(key) != null) return false;
    await _replace(_ownerFile(_id), {'owner': key});
    return true;
  }

  /// Records that the open profile belongs to [key], whose session is in it.
  /// This is how data from before there were profiles gets its owner.
  Future<void> adopt(String key) async {
    if (await _find(key) != null) return;
    await _replace(_ownerFile(_id), {'owner': key});
  }

  /// The account is deleted: what it left on this device has no owner.
  Future<void> release() async {
    final file = _ownerFile(_id);
    if (await file.exists()) await file.delete();
  }

  // ---- Changing profile ----------------------------------------------------------

  /// Restarts luma in the profile of the account [key], made when it has none,
  /// with [session] as its sign-in. The session waits in this profile's secret
  /// storage: on Windows that is a file per profile, and only the open one can
  /// be written.
  Future<void> switchTo(String key, ProfileSession session) async {
    final next = await _find(key) ?? await _create(key);
    await SecureSecretStore.instance.write(
      _handover,
      jsonEncode({'profile': next, 'session': session.toJson()}),
    );
    await _writePointer(_id, next: next);
    await _restart();
  }

  /// Restarts luma in a profile without an owner, for after signing out.
  Future<void> leave() async {
    if (await _ownerOf(_id) == null) return;
    await _writePointer(await _guest());
    await _restart();
  }

  Future<void> _restart() async {
    final restart = this.restart;
    if (restart == null) throw StateError(currentL.profileReopenLuma);
    await restart();
  }

  /// Every step can run again when luma was stopped halfway: the session only
  /// leaves the old profile once it is saved in the new one.
  Future<void> _finishSwitch(String from, String to) async {
    try {
      final saved = await SecureSecretStore().read(_handover);
      final json = saved == null ? null : jsonDecode(saved) as Map;
      if (json == null || json['profile'] != to) {
        await _writePointer(from);
        return;
      }
      final session = ProfileSession.fromJson(
        Map<String, dynamic>.from(json['session'] as Map),
      );
      _use(to);
      await session._save();
      await _writePointer(to);
      _use(from);
      await SecureSecretStore().delete(_handover);
      _use(to);
    } catch (e) {
      debugPrint('Could not finish changing profile: $e');
      final pointer = await _readPointer();
      _use(pointer.active);
    }
  }
}

/// A sign-in on its way to the profile of its account.
class ProfileSession {
  const ProfileSession({
    required this.serverUrl,
    required this.email,
    required this.token,
    required this.encryptionKey,
    required this.kdfSalt,
    required this.kdfIterations,
    this.secrets = const {},
  });

  factory ProfileSession.fromJson(Map<String, dynamic> json) => ProfileSession(
    serverUrl: json['serverUrl'] as String,
    email: json['email'] as String,
    token: json['token'] as String,
    encryptionKey: base64Decode(json['encryptionKey'] as String),
    kdfSalt: base64Decode(json['kdfSalt'] as String),
    kdfIterations: json['kdfIterations'] as int,
    secrets: Map<String, String>.from(json['secrets'] as Map),
  );

  final String serverUrl;
  final String email;
  final String token;
  final Uint8List encryptionKey;
  final Uint8List kdfSalt;
  final int kdfIterations;

  /// Entries of [SecureSecretStore] that go along.
  final Map<String, String> secrets;

  Map<String, Object?> toJson() => {
    'serverUrl': serverUrl,
    'email': email,
    'token': token,
    'encryptionKey': base64Encode(encryptionKey),
    'kdfSalt': base64Encode(kdfSalt),
    'kdfIterations': kdfIterations,
    'secrets': secrets,
  };

  Future<void> _save() async {
    for (final secret in secrets.entries) {
      await SecureSecretStore.instance.write(secret.key, secret.value);
    }
    final state = await SyncStateStore.load();
    state
      ..clearAccount()
      ..serverUrl = serverUrl
      ..email = email
      ..token = token
      ..encryptionKey = encryptionKey
      ..kdfSalt = kdfSalt
      ..kdfIterations = kdfIterations
      ..accountApproved = true
      ..pendingApprovalEmail = null
      ..pendingApprovalMode = null
      ..pendingEmailVerified = false
      ..localAccountMigrated = true;
    await state.save();
  }
}

/// The folder for files that are the same for everyone on this device, such as
/// downloaded programs, games and models. Never for anything a user made,
/// typed or signed in with: that belongs in the profile, which is what
/// `getApplicationSupportDirectory` returns.
Future<Directory> getSharedSupportDirectory() async {
  final paths = PathProviderPlatform.instance;
  return paths is _ProfilePaths
      ? paths.profiles.root
      : getApplicationSupportDirectory();
}

/// Where the games that save in the user's documents keep their files. Only the
/// first profile does; the documents are the same folder for every account.
Future<Directory> getProfileDocumentsDirectory() async {
  final paths = PathProviderPlatform.instance;
  return paths is _ProfilePaths && !paths.profiles.isFirst
      ? getApplicationSupportDirectory()
      : getApplicationDocumentsDirectory();
}

class _ProfilePaths extends PathProviderPlatform {
  _ProfilePaths(this.profiles);

  final LumaProfiles profiles;
  PathProviderPlatform get _paths => profiles._paths;

  @override
  Future<String?> getApplicationSupportPath() async => profiles.directory.path;

  @override
  Future<String?> getTemporaryPath() => _paths.getTemporaryPath();
  @override
  Future<String?> getLibraryPath() => _paths.getLibraryPath();
  @override
  Future<String?> getApplicationDocumentsPath() =>
      _paths.getApplicationDocumentsPath();
  @override
  Future<String?> getApplicationCachePath() => _paths.getApplicationCachePath();
  @override
  Future<String?> getExternalStoragePath() => _paths.getExternalStoragePath();
  @override
  Future<List<String>?> getExternalCachePaths() =>
      _paths.getExternalCachePaths();
  @override
  Future<List<String>?> getExternalStoragePaths({StorageDirectory? type}) =>
      _paths.getExternalStoragePaths(type: type);
  @override
  Future<String?> getDownloadsPath() => _paths.getDownloadsPath();
}
