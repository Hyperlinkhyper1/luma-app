import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'code_models.dart';

/// Persists Code workspace folders, sessions, and backend configuration.
class CodeStore extends ChangeNotifier {
  CodeStore._(this._file);

  final File? _file;

  CodeSettings _settings = const CodeSettings();
  final List<CodeProject> _projects = [];
  final List<CodeSession> _sessions = [];
  String? _activeProjectId;
  String? _activeSessionId;

  static CodeStore? _instance;

  CodeSettings get settings => _settings;
  List<CodeProject> get projects => List.unmodifiable(_projects);
  List<CodeSession> get sessions => List.unmodifiable(_sessions);
  String? get activeProjectId => _activeProjectId;
  String? get activeSessionId => _activeSessionId;

  CodeProject? get activeProject {
    if (_activeProjectId == null) return null;
    for (final project in _projects) {
      if (project.id == _activeProjectId) return project;
    }
    return null;
  }

  CodeSession? get activeSession {
    if (_activeSessionId == null) return null;
    for (final session in _sessions) {
      if (session.id == _activeSessionId) return session;
    }
    return null;
  }

  List<CodeSession> sessionsForProject(String projectId) =>
      _sessions.where((s) => s.projectId == projectId).toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  static Future<CodeStore> load() async {
    if (_instance != null) return _instance!;
    File? file;
    try {
      final dir = await getApplicationSupportDirectory();
      file = File(p.join(dir.path, 'luma_code_workspace.json'));
    } catch (_) {
      file = null;
    }
    final store = CodeStore._(file);
    await store._readFromDisk();
    return _instance = store;
  }

  /// Creates an isolated store backed by [file] (or in-memory when null).
  static Future<CodeStore> loadFromFile(File? file) async {
    final store = CodeStore._(file);
    await store._readFromDisk();
    return store;
  }

  Future<void> _readFromDisk() async {
    final file = _file;
    if (file == null || !await file.exists()) return;
    try {
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map<String, Object?>) return;
      if (raw['settings'] case final Map<String, Object?> s) {
        _settings = CodeSettings.fromJson(s);
      }
      _projects.clear();
      for (final item in (raw['projects'] as List?) ?? const []) {
        if (item is Map<String, Object?>) {
          final proj = CodeProject.fromJson(item);
          if (proj.id.isNotEmpty && proj.path.isNotEmpty) {
            _projects.add(proj);
          }
        }
      }
      _sessions.clear();
      for (final item in (raw['sessions'] as List?) ?? const []) {
        if (item is Map<String, Object?>) {
          final sess = CodeSession.fromJson(item);
          if (sess.id.isNotEmpty && sess.projectId.isNotEmpty) {
            _sessions.add(sess);
          }
        }
      }
      _activeProjectId = raw['activeProjectId'] as String?;
      _activeSessionId = raw['activeSessionId'] as String?;
      if (activeProject == null && _projects.isNotEmpty) {
        _activeProjectId = _projects.first.id;
      }
      if (activeSession == null && _activeProjectId != null) {
        final list = sessionsForProject(_activeProjectId!);
        _activeSessionId = list.isEmpty ? null : list.first.id;
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    final file = _file;
    if (file == null) return;
    final payload = {
      'settings': _settings.toJson(),
      'projects': [for (final proj in _projects) proj.toJson()],
      'sessions': [for (final s in _sessions) s.toJson()],
      'activeProjectId': _activeProjectId,
      'activeSessionId': _activeSessionId,
    };
    try {
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(payload), flush: true);
    } catch (_) {}
  }

  Future<void> updateSettings(CodeSettings next) async {
    _settings = next;
    notifyListeners();
    await _save();
  }

  Future<CodeProject> addProject(String folderPath) async {
    final normalized = p.normalize(folderPath);
    for (final existing in _projects) {
      if (existing.path.toLowerCase() == normalized.toLowerCase()) {
        await selectProject(existing.id);
        return existing;
      }
    }
    final name = p.basename(normalized).trim().isEmpty
        ? normalized
        : p.basename(normalized);
    final project = CodeProject(
      id: _newId('proj'),
      name: name,
      path: normalized,
      addedAt: DateTime.now(),
    );
    _projects.insert(0, project);
    _activeProjectId = project.id;
    _activeSessionId = null;
    notifyListeners();
    await _save();
    return project;
  }

  Future<void> removeProject(String projectId) async {
    _projects.removeWhere((proj) => proj.id == projectId);
    _sessions.removeWhere((s) => s.projectId == projectId);
    if (_activeProjectId == projectId) {
      _activeProjectId = _projects.isEmpty ? null : _projects.first.id;
      if (_activeProjectId != null) {
        final list = sessionsForProject(_activeProjectId!);
        _activeSessionId = list.isEmpty ? null : list.first.id;
      } else {
        _activeSessionId = null;
      }
    }
    notifyListeners();
    await _save();
  }

  Future<void> selectProject(String projectId) async {
    if (_activeProjectId == projectId) return;
    _activeProjectId = projectId;
    final list = sessionsForProject(projectId);
    _activeSessionId = list.isEmpty ? null : list.first.id;
    notifyListeners();
    await _save();
  }

  Future<CodeSession> createSession(String projectId, {String? title}) async {
    final now = DateTime.now();
    final session = CodeSession(
      id: _newId('sess'),
      projectId: projectId,
      title: title?.trim().isNotEmpty == true ? title!.trim() : 'New session',
      createdAt: now,
      updatedAt: now,
    );
    _sessions.insert(0, session);
    _activeProjectId = projectId;
    _activeSessionId = session.id;
    notifyListeners();
    await _save();
    return session;
  }

  Future<void> selectSession(String sessionId) async {
    final idx = _sessions.indexWhere((s) => s.id == sessionId);
    if (idx < 0) return;
    _activeProjectId = _sessions[idx].projectId;
    _activeSessionId = sessionId;
    notifyListeners();
    await _save();
  }

  Future<void> deleteSession(String sessionId) async {
    final idx = _sessions.indexWhere((s) => s.id == sessionId);
    if (idx < 0) return;
    final projectId = _sessions[idx].projectId;
    _sessions.removeAt(idx);
    if (_activeSessionId == sessionId) {
      final remaining = sessionsForProject(projectId);
      _activeSessionId = remaining.isEmpty ? null : remaining.first.id;
    }
    notifyListeners();
    await _save();
  }

  Future<CodeSession> appendMessage(
    String sessionId,
    CodeMessage message, {
    String? titleIfDefault,
  }) async {
    final idx = _sessions.indexWhere((s) => s.id == sessionId);
    if (idx < 0) {
      throw StateError('Unknown code session: $sessionId');
    }
    final current = _sessions[idx];
    final nextTitle =
        current.title == 'New session' &&
            titleIfDefault != null &&
            titleIfDefault.trim().isNotEmpty
        ? _truncateTitle(titleIfDefault.trim())
        : current.title;
    final updated = current.copyWith(
      title: nextTitle,
      updatedAt: DateTime.now(),
      messages: [...current.messages, message],
    );
    _sessions[idx] = updated;
    notifyListeners();
    await _save();
    return updated;
  }

  Future<void> updateMessage(
    String sessionId,
    CodeMessage updatedMessage, {
    String? externalSessionId,
    CodeBackendKind? externalSessionBackend,
    bool persist = false,
  }) async {
    final idx = _sessions.indexWhere((s) => s.id == sessionId);
    if (idx < 0) return;
    final current = _sessions[idx];
    final msgs = List<CodeMessage>.of(current.messages);
    final msgIdx = msgs.indexWhere((m) => m.id == updatedMessage.id);
    if (msgIdx < 0) {
      msgs.add(updatedMessage);
    } else {
      msgs[msgIdx] = updatedMessage;
    }
    _sessions[idx] = current.copyWith(
      updatedAt: DateTime.now(),
      externalSessionId: externalSessionId ?? current.externalSessionId,
      externalSessionBackend:
          externalSessionBackend ?? current.externalSessionBackend,
      messages: msgs,
    );
    notifyListeners();
    if (persist) {
      await _save();
    }
  }

  static String _truncateTitle(String raw) {
    final single = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (single.length <= 48) return single;
    return '${single.substring(0, 47)}…';
  }

  static int _idCounter = 0;

  static String _newId(String prefix) {
    _idCounter++;
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$_idCounter';
  }
}
