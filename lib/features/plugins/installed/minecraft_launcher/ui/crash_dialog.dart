import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/crash_diagnosis.dart';
import '../minecraft_launcher_repository.dart';
import 'launcher_kit.dart';
import 'log_section.dart';

/// Reads the log and crash report of a run that ended with an error and
/// shows what went wrong, in plain words, with what to do about it.
Future<void> showCrashDialog(
  BuildContext context, {
  required MinecraftLauncherRepository repository,
  required McInstance instance,
  required File logFile,
  required DateTime startedAt,
  required int exitCode,
  VoidCallback? onViewLogs,
}) async {
  var log = '';
  File? report;
  try {
    if (await logFile.exists()) log = await readLogTail(logFile);
    report = await crashReportSince(instance.id, startedAt);
    if (report != null) log = '$log\n${await readLogTail(report)}';
  } on FileSystemException {
    // Whatever could be read is still worth a look.
  }
  final diagnosis = diagnoseCrash(log);
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (_) => CrashDialog(
      repository: repository,
      instance: instance,
      diagnosis: diagnosis,
      exitCode: exitCode,
      logTail: log,
      report: report,
      onViewLogs: onViewLogs,
    ),
  );
}

({String title, String advice, IconData icon}) crashText(
  L t,
  CrashCause cause,
) => switch (cause) {
  CrashCause.outOfMemory => (
    title: t.mcCrashMemoryTitle,
    advice: t.mcCrashMemoryAdvice,
    icon: Icons.memory_rounded,
  ),
  CrashCause.wrongJava => (
    title: t.mcCrashJavaTitle,
    advice: t.mcCrashJavaAdvice,
    icon: Icons.coffee_rounded,
  ),
  CrashCause.badJvmArgs => (
    title: t.mcCrashJvmArgsTitle,
    advice: t.mcCrashJvmArgsAdvice,
    icon: Icons.tune_rounded,
  ),
  CrashCause.missingDependency => (
    title: t.mcCrashMissingTitle,
    advice: t.mcCrashMissingAdvice,
    icon: Icons.extension_off_rounded,
  ),
  CrashCause.incompatibleMods => (
    title: t.mcCrashIncompatibleTitle,
    advice: t.mcCrashIncompatibleAdvice,
    icon: Icons.sync_problem_rounded,
  ),
  CrashCause.duplicateMod => (
    title: t.mcCrashDuplicateTitle,
    advice: t.mcCrashDuplicateAdvice,
    icon: Icons.content_copy_rounded,
  ),
  CrashCause.modFailed => (
    title: t.mcCrashModTitle,
    advice: t.mcCrashModAdvice,
    icon: Icons.extension_rounded,
  ),
  CrashCause.graphics => (
    title: t.mcCrashGraphicsTitle,
    advice: t.mcCrashGraphicsAdvice,
    icon: Icons.monitor_rounded,
  ),
  CrashCause.corruptFile => (
    title: t.mcCrashCorruptTitle,
    advice: t.mcCrashCorruptAdvice,
    icon: Icons.broken_image_rounded,
  ),
  CrashCause.diskFull => (
    title: t.mcCrashDiskTitle,
    advice: t.mcCrashDiskAdvice,
    icon: Icons.storage_rounded,
  ),
  CrashCause.unknown => (
    title: t.mcCrashUnknownTitle,
    advice: t.mcCrashUnknownAdvice,
    icon: Icons.help_outline_rounded,
  ),
};

class CrashDialog extends StatelessWidget {
  const CrashDialog({
    super.key,
    required this.repository,
    required this.instance,
    required this.diagnosis,
    required this.exitCode,
    required this.logTail,
    this.report,
    this.onViewLogs,
  });

  final MinecraftLauncherRepository repository;
  final McInstance instance;
  final CrashDiagnosis diagnosis;
  final int exitCode;
  final String logTail;
  final File? report;
  final VoidCallback? onViewLogs;

  static const _memoryStep = 2048;
  static const _memoryCap = 16384;

  /// The one setting luma can change itself for this cause, if any.
  ({String label, Future<void> Function() run})? _fix(L t) {
    switch (diagnosis.cause) {
      case CrashCause.outOfMemory:
        final more = instance.maxMemoryMb + _memoryStep;
        if (more > _memoryCap) return null;
        return (
          label: t.mcCrashGiveMemory(more),
          run: () =>
              repository.updateInstanceSettings(instance.id, maxMemoryMb: more),
        );
      case CrashCause.badJvmArgs:
        if (instance.jvmArgs == null) return null;
        return (
          label: t.mcCrashClearJvmArgs,
          run: () =>
              repository.updateInstanceSettings(instance.id, jvmArgs: ''),
        );
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final text = crashText(t, diagnosis.cause);
    final fix = _fix(t);
    final lines = logTail.split('\n');
    return AlertDialog(
      title: Text(t.mcCrashTitle(instance.name)),
      content: SizedBox(
        width: lumaDialogWidth(context, 500),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LumaIconBadge(icon: text.icon, color: luma.danger),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          text.title,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          text.advice,
                          style: TextStyle(
                            color: luma.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (diagnosis.subjects.isNotEmpty) ...[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final subject in diagnosis.subjects)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: luma.danger.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          subject,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              if (diagnosis.evidence case final String evidence) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: luma.background,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: luma.border),
                  ),
                  child: SelectableText(
                    evidence,
                    style: TextStyle(
                      color: luma.textSecondary,
                      fontSize: 12,
                      fontFamily: mcLogFont,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                t.mcCrashExitCode('$exitCode'),
                style: TextStyle(color: luma.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 14),
              McButtonWrap(
                children: [
                  if (fix != null)
                    LumaPrimaryButton(
                      label: fix.label,
                      icon: Icons.build_rounded,
                      onTap: () async {
                        final navigator = Navigator.of(context);
                        await fix.run();
                        if (navigator.mounted) navigator.pop();
                      },
                    ),
                  if (onViewLogs != null)
                    LumaGhostButton(
                      label: t.mcCrashViewLogs,
                      icon: Icons.terminal_rounded,
                      onTap: () {
                        Navigator.pop(context);
                        onViewLogs!();
                      },
                    ),
                  if (report case final File file)
                    LumaGhostButton(
                      label: t.mcCrashOpenReport,
                      icon: Icons.description_outlined,
                      onTap: () => Process.run('explorer', [file.path]),
                    ),
                  AnalyzeWithAiButton(
                    logTail: lines
                        .skip(lines.length > 200 ? lines.length - 200 : 0)
                        .join('\n'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.commonClose),
        ),
      ],
    );
  }
}
