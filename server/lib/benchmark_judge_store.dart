import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import 'benchmark_judge.dart';

/// One run of the AI judge, as the dashboard lists it.
class JudgeRun {
  JudgeRun({
    required this.id,
    required this.upstream,
    required this.model,
    required this.effort,
    required this.voter,
    required this.kinds,
    required this.wanted,
    required this.perCall,
    required this.counted,
    required this.startedAtMs,
    this.askedPerCall = kJudgeMaxVotesPerCall,
    this.status = 'running',
  });

  final String id;

  /// `AiUpstream.name` of the key it ran on.
  final String upstream;
  final String model;
  final String effort;

  /// Who the votes are from in the arena: the model, whatever its key or
  /// effort, so a pair gets one vote per model.
  final String voter;

  /// The tests it was limited to; empty for all.
  final List<String> kinds;
  final int wanted;

  /// Matches per conversation: what was asked for, and what it came down to.
  final int askedPerCall;
  int perCall;
  String perCallNote = '';

  /// Whether the votes count in the arena.
  final bool counted;

  /// running · done · failed · stopped
  String status;
  String note = '';
  final int startedAtMs;
  int? finishedAtMs;
  int conversations = 0;
  int requests = 0;
  int inputTokens = 0;
  int outputTokens = 0;
  int cachedTokens = 0;
  double? costUsd;
  int votes = 0;

  /// What it is doing right now; not kept.
  String phase = '';
  bool stopRequested = false;

  Map<String, Object?> toJson() => {
        'id': id,
        'upstream': upstream,
        'model': model,
        'effort': effort,
        'kinds': kinds,
        'wanted': wanted,
        'askedPerCall': askedPerCall,
        'perCall': perCall,
        'perCallNote': perCallNote,
        'counted': counted,
        'status': status,
        'phase': phase,
        'note': note,
        'startedAtMs': startedAtMs,
        'finishedAtMs': finishedAtMs,
        'conversations': conversations,
        'requests': requests,
        'inputTokens': inputTokens,
        'outputTokens': outputTokens,
        'cachedTokens': cachedTokens,
        'costUsd': costUsd,
        'votes': votes,
      };
}

/// One vote of the judge with the reasons behind it.
class JudgedVote {
  const JudgedVote({
    required this.runId,
    required this.conversation,
    required this.kind,
    required this.left,
    required this.right,
    required this.verdict,
    required this.counted,
    required this.atMs,
  });

  final String runId;
  final int conversation;
  final String kind;
  final JudgeEntry left;
  final JudgeEntry right;
  final JudgeVerdict verdict;
  final bool counted;
  final int atMs;
}

/// The judge's memory, in `<data>/benchmark_judge/judge.sqlite`: every run,
/// and for every vote which entry won and why.
class BenchmarkJudgeStore {
  BenchmarkJudgeStore(String dataDir)
      : _dir = Directory('$dataDir/benchmark_judge') {
    _dir.createSync(recursive: true);
    _use((db) {
      db.execute('''
CREATE TABLE IF NOT EXISTS runs (
 id TEXT PRIMARY KEY NOT NULL,
 upstream TEXT NOT NULL, model TEXT NOT NULL, effort TEXT NOT NULL,
 voter TEXT NOT NULL, kinds TEXT NOT NULL,
 wanted INTEGER NOT NULL, askedPerCall INTEGER NOT NULL,
 perCall INTEGER NOT NULL, perCallNote TEXT NOT NULL,
 counted INTEGER NOT NULL CHECK(counted IN (0, 1)),
 status TEXT NOT NULL CHECK(status IN ('running', 'done', 'failed', 'stopped')),
 note TEXT NOT NULL, startedAtMs INTEGER NOT NULL, finishedAtMs INTEGER,
 conversations INTEGER NOT NULL, requests INTEGER NOT NULL,
 inputTokens INTEGER NOT NULL, outputTokens INTEGER NOT NULL,
 cachedTokens INTEGER NOT NULL, costUsd REAL
);
CREATE TABLE IF NOT EXISTS votes (
 id INTEGER PRIMARY KEY AUTOINCREMENT,
 runId TEXT NOT NULL REFERENCES runs(id) ON DELETE CASCADE,
 conversation INTEGER NOT NULL, kind TEXT NOT NULL,
 leftId TEXT NOT NULL, leftModel TEXT NOT NULL,
 rightId TEXT NOT NULL, rightModel TEXT NOT NULL,
 outcome TEXT NOT NULL CHECK(outcome IN ('left', 'right', 'tie')),
 reason TEXT NOT NULL, leftNotes TEXT NOT NULL, rightNotes TEXT NOT NULL,
 confidence TEXT NOT NULL, looks INTEGER NOT NULL,
 counted INTEGER NOT NULL CHECK(counted IN (0, 1)), atMs INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS votes_run ON votes(runId);
CREATE INDEX IF NOT EXISTS votes_kind ON votes(kind, id);
CREATE INDEX IF NOT EXISTS votes_left ON votes(leftId);
CREATE INDEX IF NOT EXISTS votes_right ON votes(rightId);
PRAGMA user_version = 1;
''');
      // A run lives in memory; one that was going when the server stopped
      // keeps its votes but goes no further.
      db.execute("UPDATE runs SET status = 'stopped', finishedAtMs = startedAtMs, "
          "note = 'The server restarted during this run. Its votes were kept.' "
          "WHERE status = 'running'");
    });
  }

  final Directory _dir;

  /// Opening sheets the renderer made, by what they show.
  Directory get views => Directory('${_dir.path}/views');

  T _use<T>(T Function(Database) action) {
    final db = sqlite3.open('${_dir.path}/judge.sqlite');
    try {
      db.execute('PRAGMA foreign_keys = ON; PRAGMA busy_timeout = 5000; '
          'PRAGMA trusted_schema = OFF;');
      return action(db);
    } finally {
      db.dispose();
    }
  }

  void saveRun(JudgeRun run) => _use((db) => db.execute('''
INSERT INTO runs (id, upstream, model, effort, voter, kinds, wanted, askedPerCall,
 perCall, perCallNote, counted, status, note, startedAtMs, finishedAtMs,
 conversations, requests, inputTokens, outputTokens, cachedTokens, costUsd)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(id) DO UPDATE SET perCall = excluded.perCall,
 perCallNote = excluded.perCallNote, status = excluded.status,
 note = excluded.note, finishedAtMs = excluded.finishedAtMs,
 conversations = excluded.conversations, requests = excluded.requests,
 inputTokens = excluded.inputTokens, outputTokens = excluded.outputTokens,
 cachedTokens = excluded.cachedTokens, costUsd = excluded.costUsd''', [
        run.id, run.upstream, run.model, run.effort, run.voter, //
        jsonEncode(run.kinds), run.wanted, run.askedPerCall, run.perCall,
        run.perCallNote, run.counted ? 1 : 0, run.status, run.note,
        run.startedAtMs, run.finishedAtMs, run.conversations, run.requests,
        run.inputTokens, run.outputTokens, run.cachedTokens, run.costUsd,
      ]));

  void addVote(JudgedVote v) => _use((db) => db.execute('''
INSERT INTO votes (runId, conversation, kind, leftId, leftModel, rightId,
 rightModel, outcome, reason, leftNotes, rightNotes, confidence, looks,
 counted, atMs) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''', [
        v.runId, v.conversation, v.kind, v.left.id, v.left.model, //
        v.right.id, v.right.model, v.verdict.outcome, v.verdict.reason,
        v.verdict.leftNotes, v.verdict.rightNotes, v.verdict.confidence,
        v.verdict.looks, v.counted ? 1 : 0, v.atMs,
      ]));

  /// The newest runs first.
  List<JudgeRun> runs({int limit = 30}) => _use((db) => [
        for (final r in db.select(
            'SELECT *, (SELECT COUNT(*) FROM votes WHERE runId = runs.id) AS votes '
            'FROM runs ORDER BY startedAtMs DESC, id DESC LIMIT ?',
            [limit]))
          JudgeRun(
            id: r['id'] as String,
            upstream: r['upstream'] as String,
            model: r['model'] as String,
            effort: r['effort'] as String,
            voter: r['voter'] as String,
            kinds: (jsonDecode(r['kinds'] as String) as List).cast<String>(),
            wanted: r['wanted'] as int,
            askedPerCall: r['askedPerCall'] as int,
            perCall: r['perCall'] as int,
            counted: r['counted'] == 1,
            startedAtMs: r['startedAtMs'] as int,
            status: r['status'] as String,
          )
            ..perCallNote = r['perCallNote'] as String
            ..note = r['note'] as String
            ..finishedAtMs = r['finishedAtMs'] as int?
            ..conversations = r['conversations'] as int
            ..requests = r['requests'] as int
            ..inputTokens = r['inputTokens'] as int
            ..outputTokens = r['outputTokens'] as int
            ..cachedTokens = r['cachedTokens'] as int
            ..costUsd = (r['costUsd'] as num?)?.toDouble()
            ..votes = r['votes'] as int,
      ]);

  /// The pairs [voter] already judged, as [judgePairKey]s.
  Set<String> judgedPairs(String voter) => _use((db) => {
        for (final r in db.select(
            'SELECT leftId, rightId FROM votes JOIN runs ON runs.id = runId '
            'WHERE voter = ?',
            [voter]))
          judgePairKey(r['leftId'] as String, r['rightId'] as String),
      });

  /// Votes with their reasons, newest first: of one run, one test, or with
  /// [text] in a model's name or a reason. [total] counts all that match.
  ({int total, List<Map<String, Object?>> votes}) votes(
      {String run = '',
      String kind = '',
      String text = '',
      int limit = 25,
      int offset = 0}) {
    final where = [
      if (run.isNotEmpty) 'runId = ?',
      if (kind.isNotEmpty) 'kind = ?',
      if (text.isNotEmpty)
        "(leftModel || ' ' || rightModel || ' ' || leftId || ' ' || rightId || ' ' "
            "|| reason || ' ' || leftNotes || ' ' || rightNotes) LIKE ? ESCAPE '\\'",
    ];
    final filter = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final values = [
      if (run.isNotEmpty) run,
      if (kind.isNotEmpty) kind,
      if (text.isNotEmpty)
        '%${text.replaceAllMapped(RegExp(r'[\\%_]'), (m) => '\\${m[0]}')}%',
    ];
    return _use((db) => (
          total: db
              .select('SELECT COUNT(*) AS n FROM votes $filter', values)
              .single['n'] as int,
          votes: [
            for (final r in db.select(
                'SELECT votes.*, model AS judge, effort FROM votes '
                'JOIN runs ON runs.id = runId $filter '
                'ORDER BY votes.id DESC LIMIT ? OFFSET ?',
                [...values, limit, offset]))
              {...r},
          ],
        ));
  }

  /// Forgets a run and its votes; answers with those that counted, so they can
  /// leave the arena as well.
  List<Map<String, Object?>> deleteRun(String id) => _use((db) {
        final counted = [
          for (final r in db
              .select('SELECT * FROM votes WHERE runId = ? AND counted = 1', [id]))
            {...r},
        ];
        db.execute('DELETE FROM runs WHERE id = ?', [id]);
        return counted;
      });
}
