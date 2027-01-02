import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'util.dart';

/// One account's complaint about a scene it was shown in the benchmark
/// arena, filed from the app and worked through on the admin dashboard's
/// Inbox tab.
class BenchmarkReport {
  BenchmarkReport({
    required this.id,
    required this.userId,
    required this.email,
    required this.kind,
    required this.contestant,
    required this.model,
    required this.reason,
    required this.note,
    required this.createdAtMs,
    this.status = statusPending,
    this.decidedAtMs,
    this.adminNote,
  });

  static const statusPending = 'pending';
  static const statusDismissed = 'dismissed';
  static const statusHidden = 'hidden';

  final String id;
  final String userId;
  final String email;
  final String kind;
  final String contestant;

  /// The model name the app showed, kept for the dashboard only: it is
  /// whatever the reporter's app knew, so nothing trusts it.
  final String model;

  /// One of [BenchmarkReportStore.reasons].
  final String reason;
  final String note;
  final int createdAtMs;
  String status;
  int? decidedAtMs;
  String? adminNote;

  bool get isPending => status == statusPending;

  Map<String, Object?> toJson() => {
        'id': id,
        'u': userId,
        'email': email,
        'kind': kind,
        'contestant': contestant,
        'model': model,
        'reason': reason,
        'note': note,
        'createdAtMs': createdAtMs,
        'status': status,
        if (decidedAtMs != null) 'decidedAtMs': decidedAtMs,
        if (adminNote != null) 'adminNote': adminNote,
      };

  static BenchmarkReport? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final userId = json['u'];
    final kind = json['kind'];
    final contestant = json['contestant'];
    final reason = json['reason'];
    final status = json['status'];
    if (id is! String ||
        userId is! String ||
        kind is! String ||
        contestant is! String ||
        reason is! String ||
        status is! String) {
      return null;
    }
    final created = json['createdAtMs'];
    final decided = json['decidedAtMs'];
    final adminNote = json['adminNote'];
    return BenchmarkReport(
      id: id,
      userId: userId,
      email: json['email'] is String ? json['email'] as String : '',
      kind: kind,
      contestant: contestant,
      model: json['model'] is String ? json['model'] as String : '',
      reason: reason,
      note: json['note'] is String ? json['note'] as String : '',
      createdAtMs: created is num ? created.toInt() : 0,
      status: status,
      decidedAtMs: decided is num ? decided.toInt() : null,
      adminNote: adminNote is String ? adminNote : null,
    );
  }
}

/// Why [BenchmarkReportStore.file] turned a report away.
enum BenchmarkReportRejection { duplicate, tooMany }

/// What the operator chose for a report on the dashboard.
enum BenchmarkReportDecision {
  /// Nothing wrong with the scene; the report is closed.
  dismiss,

  /// The scene leaves every account's arena until it is unhidden.
  hide,

  /// As [hide], and every vote the scene was part of is dropped too.
  hideAndClear,
}

/// Arena reports and the scenes the operator hid because of them, in
/// `<data>/benchmark_reports.json`.
///
/// A hidden scene is left out of every account's arena: it is never picked
/// for a head-to-head, and the votes it was in stop counting towards the
/// shared ranking (they are kept, so unhiding it brings them back, unless
/// the operator chose to clear them).
class BenchmarkReportStore {
  BenchmarkReportStore(String dataDir)
      : _path = '$dataDir/benchmark_reports.json' {
    _load();
  }

  static const reasons = {'broken', 'blank', 'offensive', 'off_prompt', 'other'};

  static const maxNoteLength = 500;

  /// How the user id of an AI judge starts; accounts never have a colon.
  static const judgePrefix = 'ai:';

  /// Open reports one account may have at once.
  static const maxPendingPerUser = 30;

  /// Decided reports kept for the dashboard's history; older ones go.
  static const maxDecidedKept = 500;

  final String _path;
  final AsyncLock _lock = AsyncLock();
  final List<BenchmarkReport> _reports = [];
  final Map<String, Set<String>> _hidden = {};
  final math.Random _rng = math.Random.secure();

  void _load() {
    final file = File(_path);
    if (!file.existsSync()) return;
    try {
      final data = jsonDecode(file.readAsStringSync());
      if (data is! Map) return;
      for (final r in (data['reports'] as List? ?? const [])) {
        if (BenchmarkReport.fromJson(r) case final report?) {
          _reports.add(report);
        }
      }
      final hidden = data['hidden'];
      if (hidden is Map) {
        for (final e in hidden.entries) {
          if (e.key is! String || e.value is! List) continue;
          _hidden[e.key as String] = {
            for (final id in e.value as List)
              if (id is String) id,
          };
        }
      }
    } catch (e) {
      stderr.writeln('benchmark_reports.json unreadable, starting empty: $e');
    }
  }

  Future<void> _save() async {
    await Directory(File(_path).parent.path).create(recursive: true);
    await atomicWriteString(
      _path,
      jsonEncode({
        'version': 1,
        'reports': [for (final r in _reports) r.toJson()],
        'hidden': {
          for (final e in _hidden.entries)
            if (e.value.isNotEmpty) e.key: (e.value.toList()..sort()),
        },
      }),
    );
  }

  String _newId() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return List.generate(16, (_) => chars[_rng.nextInt(chars.length)]).join();
  }

  /// Every report, newest first.
  List<BenchmarkReport> get all =>
      _reports.toList()..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));

  List<BenchmarkReport> get pending =>
      all.where((r) => r.isPending).toList();

  BenchmarkReport? byId(String id) =>
      _reports.where((r) => r.id == id).firstOrNull;

  /// Scenes hidden from [kind]'s arena.
  Set<String> hiddenIn(String kind) => Set.unmodifiable(_hidden[kind] ?? {});

  /// Every hidden scene, by test kind.
  Map<String, Set<String>> get hidden => {
        for (final e in _hidden.entries)
          if (e.value.isNotEmpty) e.key: Set.unmodifiable(e.value),
      };

  /// Scenes in [kind] that [userId] has an open report on, so their arena
  /// can stop showing them while the operator decides.
  Set<String> reportedBy(String userId, String kind) => {
        for (final r in _reports)
          if (r.isPending && r.userId == userId && r.kind == kind)
            r.contestant,
      };

  /// Open reports on the same scene as [report], itself included.
  int openReportsOn(BenchmarkReport report) => _reports
      .where((r) =>
          r.isPending &&
          r.kind == report.kind &&
          r.contestant == report.contestant)
      .length;

  /// Files a report, or says why it was refused.
  ///
  /// An [automatic] one comes from the AI judge. It has no limit on open
  /// reports, and a scene gets only one: not another while one from any judge
  /// is open, nor after the operator dismissed one.
  Future<(BenchmarkReport?, BenchmarkReportRejection?)> file({
    required String userId,
    required String email,
    required String kind,
    required String contestant,
    required String model,
    required String reason,
    required String note,
    bool automatic = false,
  }) =>
      _lock.synchronized(() async {
        if (automatic &&
            _reports.any((r) =>
                r.userId.startsWith(judgePrefix) &&
                r.kind == kind &&
                r.contestant == contestant &&
                r.status != BenchmarkReport.statusHidden)) {
          return (null, BenchmarkReportRejection.duplicate);
        }
        var open = 0;
        for (final r in _reports) {
          if (!r.isPending || r.userId != userId) continue;
          if (r.kind == kind && r.contestant == contestant) {
            return (null, BenchmarkReportRejection.duplicate);
          }
          open++;
        }
        if (!automatic && open >= maxPendingPerUser) {
          return (null, BenchmarkReportRejection.tooMany);
        }
        final report = BenchmarkReport(
          id: _newId(),
          userId: userId,
          email: email,
          kind: kind,
          contestant: contestant,
          model: model,
          reason: reason,
          note: note,
          createdAtMs: DateTime.now().millisecondsSinceEpoch,
        );
        _reports.add(report);
        await _save();
        return (report, null);
      });

  /// Closes report [id] with [decision]. Hiding the scene closes every
  /// other open report on it as well. A clear can be retried on a closed
  /// report while its scene is still hidden. The callback runs under the
  /// report lock so the scene cannot be unhidden while votes are cleared.
  Future<BenchmarkReport?> decide(
    String id,
    BenchmarkReportDecision decision, {
    String? note,
    Future<void> Function(BenchmarkReport)? clearVotes,
  }) =>
      _lock.synchronized(() async {
        final report = byId(id);
        if (report == null) return null;
        if (!report.isPending) {
          if (decision != BenchmarkReportDecision.hideAndClear ||
              report.status != BenchmarkReport.statusHidden ||
              !(_hidden[report.kind]?.contains(report.contestant) ?? false)) {
            return null;
          }
          await _save();
          await clearVotes?.call(report);
          return report;
        }
        final now = DateTime.now().millisecondsSinceEpoch;
        void close(BenchmarkReport r, String status) {
          r.status = status;
          r.decidedAtMs = now;
          r.adminNote = note;
        }

        if (decision == BenchmarkReportDecision.dismiss) {
          close(report, BenchmarkReport.statusDismissed);
        } else {
          (_hidden[report.kind] ??= {}).add(report.contestant);
          for (final r in _reports) {
            if (r.isPending &&
                r.kind == report.kind &&
                r.contestant == report.contestant) {
              close(r, BenchmarkReport.statusHidden);
            }
          }
        }
        _trimDecided();
        await _save();
        if (decision == BenchmarkReportDecision.hideAndClear) {
          await clearVotes?.call(report);
        }
        return report;
      });

  /// Dismisses every open report filed at or before [upToMs], so one that came
  /// in after the operator loaded the list stays open. Returns how many closed.
  Future<int> dismissAll({required int upToMs}) =>
      _lock.synchronized(() async {
        final open = _reports
            .where((r) => r.isPending && r.createdAtMs <= upToMs)
            .toList();
        if (open.isEmpty) return 0;
        final now = DateTime.now().millisecondsSinceEpoch;
        for (final r in open) {
          r.status = BenchmarkReport.statusDismissed;
          r.decidedAtMs = now;
        }
        _trimDecided();
        await _save();
        return open.length;
      });

  /// Hides [contestant] from [kind]'s arena without a report.
  Future<void> hide(String kind, String contestant) =>
      _lock.synchronized(() async {
        if ((_hidden[kind] ??= {}).add(contestant)) await _save();
      });

  /// Puts a hidden scene back into the arena. False when it wasn't hidden.
  Future<bool> unhide(String kind, String contestant) =>
      _lock.synchronized(() async {
        final set = _hidden[kind];
        if (set == null || !set.remove(contestant)) return false;
        if (set.isEmpty) _hidden.remove(kind);
        await _save();
        return true;
      });

  /// Drops a deleted account's reports.
  Future<void> forgetUser(String userId) => _lock.synchronized(() async {
        final before = _reports.length;
        _reports.removeWhere((r) => r.userId == userId);
        if (_reports.length != before) await _save();
      });

  void _trimDecided() {
    final decided = _reports.where((r) => !r.isPending).toList()
      ..sort((a, b) => (b.decidedAtMs ?? 0).compareTo(a.decidedAtMs ?? 0));
    if (decided.length <= maxDecidedKept) return;
    final drop = decided.skip(maxDecidedKept).toSet();
    _reports.removeWhere(drop.contains);
  }
}
