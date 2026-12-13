import 'dart:convert';
import 'dart:io';

import 'mc_paths.dart';

enum CrashCause {
  outOfMemory,
  wrongJava,
  badJvmArgs,
  missingDependency,
  incompatibleMods,
  duplicateMod,
  modFailed,
  graphics,
  corruptFile,
  diskFull,
  unknown,
}

/// What a failed run's output points at: the likely [cause], the mod or mods
/// it names, and the line that gave it away.
class CrashDiagnosis {
  const CrashDiagnosis(this.cause, {this.subjects = const [], this.evidence});

  final CrashCause cause;

  /// Mod or library names, in the order the log mentions them. For
  /// [CrashCause.missingDependency] these are the missing ones.
  final List<String> subjects;
  final String? evidence;
}

class _Rule {
  const _Rule(this.cause, this.patterns, {this.manySubjects = false});
  final CrashCause cause;

  /// Tried in order. A `name` group names the mod to blame.
  final List<String> patterns;
  final bool manySubjects;
}

/// Most specific first: an out-of-memory error often drags a mod's stack
/// trace along, and a missing dependency usually also prints a loader error.
const _rules = [
  _Rule(CrashCause.badJvmArgs, [
    r'Unrecognized VM option .*',
    r'Unrecognized option: .*',
    r'Conflicting collector combinations.*',
    r'Invalid (?:maximum|initial) heap size.*',
    r'Initial heap size set to a larger value than the maximum heap size',
  ]),
  _Rule(CrashCause.outOfMemory, [
    r'java\.lang\.OutOfMemoryError.*',
    r'Could not reserve enough space for .*',
    r'There is insufficient memory for the Java Runtime Environment.*',
  ]),
  _Rule(CrashCause.diskFull, [
    r'.*There is not enough space on the disk.*',
    r'.*No space left on device.*',
  ]),
  _Rule(CrashCause.wrongJava, [
    r'.*UnsupportedClassVersionError.*',
    r'.*has been compiled by a more recent version of the Java Runtime.*',
    r".*requires (?:any )?version .* of 'OpenJDK.*",
    r'.*requires .*\(java\).*wrong version.*',
  ]),
  _Rule(CrashCause.missingDependency, [
    r"requires (?:any version|version [^\n]*?|[^\n]*? or later|[^\n]*?) of (?:mod )?(?:'(?<name>[^'\n]+)' \([^)\n]+\)|(?<id>[\w-]+)), which is missing",
    r"Mod ID: '(?<name>[^']+)', Requested by: '[^']+', Expected range: '[^']*', Actual version: '\[MISSING\]'",
    r'Mod §?\w*(?:[\w-]+)§?\w* requires §?\w*(?<name>[\w-]+)§?\w* [^\n]*(?:or above|not installed)',
  ], manySubjects: true),
  _Rule(CrashCause.duplicateMod, [
    r"(?:Found a duplicate mod|Found duplicate mods?|Duplicate mods? found)[^\n]*?(?:mod '?(?<name>[\w-]+)'?|$)",
    r"Mod ID: '(?<name>[^']+)' from mod files:",
    r'DuplicateModsFoundException.*',
  ]),
  _Rule(CrashCause.incompatibleMods, [
    r"Mod '(?<name>[^']+)' \([^)\n]+\) [^\n]*is incompatible with[^\n]*",
    r"Remove mod '(?<name>[^']+)'[^\n]*",
    r'Incompatible mods? (?:set|found)[^\n]*',
    r"Replace mod '(?<name>[^']+)'[^\n]*",
  ], manySubjects: true),
  _Rule(CrashCause.graphics, [
    r'.*GLFW error (?:65542|65543|65545)\b.*',
    r'.*(?:Pixel format not accelerated|does not appear to support OpenGL).*',
    r'#?\s*C\s+\[(?:nvoglv64|atio6axx|atidxx64|ig\w*icd64|amdvlk64)[^\n]*',
  ]),
  _Rule(CrashCause.corruptFile, [
    r'.*(?:zip END header not found|Invalid or corrupt jarfile|error in opening zip file|invalid LOC header).*',
  ]),
  _Rule(CrashCause.modFailed, [
    r"Could not execute entrypoint stage '[^']+' due to errors, provided by '(?<name>[^']+)'",
    r'Mixin apply for mod (?<name>[\w-]+) failed[^\n]*',
    r'Mixin \[[^\]\n]*? from mod (?<name>[\w-]+)\][^\n]*(?:FAILED|failed)[^\n]*',
    r'Failure message: (?<name>.+?) \([\w-]+\) (?:has failed to load correctly|encountered an error)[^\n]*',
  ], manySubjects: true),
];

final _compiled = [
  for (final rule in _rules)
    (
      rule: rule,
      patterns: [for (final p in rule.patterns) RegExp(p, multiLine: true)],
    ),
];

String? _group(RegExpMatch match, String name) =>
    match.groupNames.contains(name) ? match.namedGroup(name) : null;

/// Reads a game log, with any crash report appended to it, for a cause luma
/// knows how to explain.
CrashDiagnosis diagnoseCrash(String text) {
  for (final (:rule, :patterns) in _compiled) {
    for (final pattern in patterns) {
      final matches = pattern.allMatches(text).take(40).toList();
      if (matches.isEmpty) continue;
      final subjects = <String>{};
      for (final match in matches) {
        final subject = _group(match, 'name') ?? _group(match, 'id');
        if (subject != null && subject.trim().isNotEmpty) {
          subjects.add(subject.trim());
        }
        if (!rule.manySubjects) break;
      }
      return CrashDiagnosis(
        rule.cause,
        subjects: subjects.take(6).toList(),
        evidence: _lineAt(text, matches.first.start),
      );
    }
  }
  return CrashDiagnosis(CrashCause.unknown, evidence: _headline(text));
}

String _lineAt(String text, int offset) {
  final start = offset == 0 ? 0 : text.lastIndexOf('\n', offset - 1) + 1;
  final end = text.indexOf('\n', offset);
  return _short(text.substring(start, end < 0 ? text.length : end));
}

String _short(String line) {
  final trimmed = line.trim();
  return trimmed.length <= 240 ? trimmed : '${trimmed.substring(0, 240)}…';
}

/// The best single line to show when no rule matched: the root cause of the
/// last stack trace, else the crash report's own description.
String? _headline(String text) {
  final causes = RegExp(
    r'^\s*Caused by: .+$',
    multiLine: true,
  ).allMatches(text);
  if (causes.isNotEmpty) return _short(causes.last.group(0)!);
  final exception = RegExp(
    r'^[\w$.]+(?:Exception|Error)(?::.*)?$',
    multiLine: true,
  ).allMatches(text);
  if (exception.isNotEmpty) return _short(exception.last.group(0)!);
  final description = RegExp(
    r'^Description: .+$',
    multiLine: true,
  ).firstMatch(text);
  return description == null ? null : _short(description.group(0)!);
}

/// The crash report the game wrote for a run that started at [since]: the
/// newest one in `crash-reports/`, or null when it wrote none.
Future<File?> crashReportSince(String instanceId, DateTime since) async {
  final dir = await McPaths.instanceDir(instanceId);
  final sep = Platform.pathSeparator;
  File? newest;
  DateTime? newestTime;
  for (final folder in [
    Directory('${dir.path}${sep}crash-reports'),
    dir,
  ]) {
    if (!await folder.exists()) continue;
    await for (final entity in folder.list()) {
      if (entity is! File) continue;
      final name = entity.path.split(sep).last;
      final isReport = identical(folder, dir)
          ? name.startsWith('hs_err_pid') && name.endsWith('.log')
          : name.endsWith('.txt');
      if (!isReport) continue;
      final modified = (await entity.stat()).modified;
      if (modified.isBefore(since)) continue;
      if (newestTime == null || modified.isAfter(newestTime)) {
        newest = entity;
        newestTime = modified;
      }
    }
  }
  return newest;
}

/// Reads at most the last [maxBytes] of a log; a modded run can write
/// hundreds of megabytes.
Future<String> readLogTail(File file, {int maxBytes = 2 * 1024 * 1024}) async {
  final length = await file.length();
  final chunks = await file
      .openRead(length > maxBytes ? length - maxBytes : 0)
      .expand((chunk) => chunk)
      .toList();
  return utf8.decode(chunks, allowMalformed: true);
}
