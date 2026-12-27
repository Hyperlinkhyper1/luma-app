import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/library_view.dart';
import '../logic/version_change.dart';
import '../logic/version_plan.dart';
import '../minecraft_launcher_repository.dart';
import 'instance_actions.dart';

/// The second step of changing a version: which mods come along, what to do
/// with the ones that can't, and the change itself. Closes the dialog with the
/// new version once it is done.
class VersionReview extends StatefulWidget {
  const VersionReview({
    super.key,
    required this.repository,
    required this.instance,
    required this.target,
    required this.releases,
    required this.onBack,
    this.planner,
  });
  final MinecraftLauncherRepository repository;
  final McInstance instance;
  final VersionTarget target;
  final Map<String, DateTime> releases;
  final VoidCallback onBack;
  final VersionPlanner? planner;

  @override
  State<VersionReview> createState() => _VersionReviewState();
}

class _VersionReviewState extends State<VersionReview> {
  VersionPlan? _plan;
  final _choices = <int, LeftOutChoice>{};
  bool _backUp = true;
  (int, int) _checked = (0, 0);
  String? _error;

  /// What is going on while the change is being made, null otherwise.
  ({String status, double? fraction})? _progress;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() {
      _plan = null;
      _checked = (0, 0);
      _error = null;
    });
    try {
      final plan =
          await (widget.planner ??
                  VersionPlanner(repository: widget.repository))
              .make(
                instance: widget.instance,
                target: widget.target,
                releases: widget.releases,
                onProgress: (done, total) {
                  if (mounted) setState(() => _checked = (done, total));
                },
              );
      if (mounted) setState(() => _plan = plan);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _apply(VersionPlan plan) async {
    final t = L.of(context);
    setState(() {
      _error = null;
      _progress = (status: t.mcVersionApplying, fraction: null);
    });
    try {
      await VersionChange.apply(
        repository: widget.repository,
        plan: plan,
        choices: _choices,
        backUpWorlds: _backUp,
        onStatus: (status, fraction) {
          if (!mounted) return;
          setState(() => _progress = (status: status, fraction: fraction));
        },
      );
      if (mounted) Navigator.pop(context, widget.target.versionId);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _progress = null;
        _error = e is VersionChangeException && !e.restored
            ? '$e'
            : '${t.mcVersionFailed}\n$e';
      });
    }
  }

  LeftOutChoice _choiceOf(LeftOutMod mod) =>
      _choices[mod.item.id] ?? LeftOutChoice.disable;

  String _reason(L t, LeftOutMod mod) => switch (mod.reason) {
    LeftOutReason.noVersion => t.mcVersionNoVersion(_targetName),
    LeftOutReason.unknown => t.mcVersionUnknown,
    LeftOutReason.noDownload => t.mcVersionNoDownload,
    LeftOutReason.noKey => t.mcVersionNoKey,
    LeftOutReason.noLoader => t.mcVersionNoLoader,
    LeftOutReason.needs => t.mcVersionNeeds(mod.needs!),
    LeftOutReason.duplicate => t.mcVersionDuplicate,
  };

  String get _targetName => widget.target.loader == 'vanilla'
      ? widget.target.versionId
      : '${loaderDisplayName(widget.target.loader)} '
            '${widget.target.versionId}';

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final plan = _plan;
    final busy = _progress != null;
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        title: Text(t.mcVersionReview(_targetName)),
        content: SizedBox(
          width: lumaDialogWidth(context, 540),
          child: busy
              ? _status(_progress!.status, _progress!.fraction)
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error case final error?) ...[
                        Text(
                          error,
                          style: TextStyle(
                            color: context.luma.danger,
                            fontSize: 13,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (plan != null)
                        ..._review(t, plan)
                      else if (_error == null)
                        _status(
                          t.mcVersionChecking(_checked.$1, _checked.$2),
                          _checked.$2 == 0 ? null : _checked.$1 / _checked.$2,
                        ),
                    ],
                  ),
                ),
        ),
        actions: busy
            ? null
            : [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(t.commonCancel),
                ),
                TextButton(
                  onPressed: widget.onBack,
                  child: Text(t.commonBack),
                ),
                if (_error != null)
                  TextButton(
                    onPressed: _check,
                    child: Text(t.commonRetry),
                  )
                else
                  TextButton(
                    onPressed: plan == null ? null : () => _apply(plan),
                    child: Text(t.mcVersionChange),
                  ),
              ],
      ),
    );
  }

  Widget _status(String text, double? fraction) {
    final luma = context.luma;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(text, style: TextStyle(color: luma.textPrimary, fontSize: 14)),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 6,
            backgroundColor: luma.border,
            valueColor: AlwaysStoppedAnimation(luma.accent),
          ),
        ),
      ],
    );
  }

  List<Widget> _review(L t, VersionPlan plan) {
    final luma = context.luma;
    final heading = TextStyle(
      color: luma.textPrimary,
      fontSize: 14,
      fontWeight: FontWeight.w700,
    );
    final small = TextStyle(color: luma.textMuted, fontSize: 12.5, height: 1.4);
    final danger = small.copyWith(color: luma.danger);
    return [
      if (plan.worlds.isNotEmpty) ...[
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _backUp,
          onChanged: (value) => setState(() => _backUp = value ?? true),
          title: Text(t.mcVersionBackUp(plan.worlds.length)),
          subtitle: Text(t.mcVersionBackUpHint, style: small),
        ),
        const SizedBox(height: 4),
        if (plan.worldsAtRisk.isNotEmpty)
          Text(
            t.mcVersionWorldsAtRisk(
              widget.target.versionId,
              plan.worldsAtRisk.map((w) => w.name).join(', '),
            ),
            style: danger,
          )
        else
          Text(t.mcVersionOneWay(widget.target.versionId), style: small),
        const SizedBox(height: 14),
      ],
      if (plan.otherLauncherDir case final dir?) ...[
        Text(t.mcVersionLinked(dir), style: danger),
        const SizedBox(height: 14),
      ],
      if (plan.leftOut.isNotEmpty) ...[
        Text(t.mcVersionLeftOut(plan.leftOut.length), style: heading),
        const SizedBox(height: 4),
        Text(t.mcVersionLeftOutHint, style: small),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (choice, label) in [
              (LeftOutChoice.disable, t.mcVersionDisableAll),
              (LeftOutChoice.remove, t.mcVersionRemoveAll),
            ])
              McChip(
                label: label,
                selected: plan.leftOut.every((m) => _choiceOf(m) == choice),
                onTap: () => setState(() {
                  for (final mod in plan.leftOut) {
                    _choices[mod.item.id] = choice;
                  }
                }),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (final mod in plan.leftOut)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        VersionPlanner.nameOf(mod.item),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 13.5,
                        ),
                      ),
                      Text(_reason(t, mod), style: small),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                DropdownButton<LeftOutChoice>(
                  value: _choiceOf(mod),
                  underline: const SizedBox(),
                  style: TextStyle(color: luma.textPrimary, fontSize: 13),
                  dropdownColor: luma.surface,
                  items: [
                    for (final (choice, label) in [
                      (LeftOutChoice.disable, t.commonDisable),
                      (LeftOutChoice.remove, t.commonRemove),
                      (LeftOutChoice.keep, t.mcVersionKeep),
                    ])
                      DropdownMenuItem(value: choice, child: Text(label)),
                  ],
                  onChanged: (choice) =>
                      setState(() => _choices[mod.item.id] = choice!),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
      ],
      if (plan.updates.isNotEmpty)
        _fold(t.mcVersionUpdates(plan.updates.length), [
          for (final u in plan.updates)
            (VersionPlanner.nameOf(u.item), u.version.versionNumber),
        ]),
      if (plan.added.isNotEmpty)
        _fold(t.mcVersionAdded(plan.added.length), [
          for (final d in plan.added)
            (d.project.title, d.version.versionNumber),
        ]),
      if (plan.kept.isNotEmpty)
        _fold(t.mcVersionKept(plan.kept.length), [
          for (final item in plan.kept) (VersionPlanner.nameOf(item), ''),
        ]),
      if (plan.missing.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(t.mcVersionMissing(plan.missing.join(', ')), style: danger),
      ],
    ];
  }

  Widget _fold(String title, List<(String, String)> rows) {
    final luma = context.luma;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 6),
        dense: true,
        title: Text(
          title,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        children: [
          for (final (name, detail) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
