import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../account/plan.dart';
import '../account/plan_selection_page.dart';
import '../app/widgets.dart';
import '../features/chat/account/assistant_panels.dart';
import '../features/chat/chat_usage.dart';
import '../features/chat/memory/assistant_memory_scope.dart';
import '../features/chat/providers/ai_modes.dart';
import '../features/plugins/plugin_repository.dart';
import '../features/plugins/plugin_scope.dart';
import '../l10n/app_localizations.dart';
import '../sync/sync_scope.dart';
import '../sync/sync_service.dart';
import '../theme/luma_theme.dart';
import 'settings_scope.dart';

const _aiUsagePluginId = 'ai-usage';

/// Settings → Usage, laid out like the Claude app's usage page: the plan
/// beside the title, a one-line verdict, the Luma AI session and weekly
/// limits with when each resets, the weekly extras, storage, and finally
/// the purchased credits that take over once a limit is hit.
class UsageSection extends StatefulWidget {
  const UsageSection({super.key, this.onOpenPlugin});

  final ValueChanged<String>? onOpenPlugin;

  @override
  State<UsageSection> createState() => _UsageSectionState();
}

class _UsageSectionState extends State<UsageSection> {
  Future<AiServerStatus?>? _status;
  SyncService? _usageSync;
  int? _usageRevision;
  String? _usageToken;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final sync = SyncScope.of(context);
    if (!identical(_usageSync, sync)) {
      _usageSync?.removeListener(_onUsageChanged);
      _usageSync = sync;
      sync.addListener(_onUsageChanged);
      _status = null;
    }
    if (_status == null ||
        _usageRevision != sync.aiUsageRevision ||
        _usageToken != sync.authToken) {
      _reloadUsage(sync);
    }
  }

  void _reloadUsage(SyncService sync) {
    _usageRevision = sync.aiUsageRevision;
    _usageToken = sync.authToken;
    _status = sync.aiStatus();
  }

  void _onUsageChanged() {
    final sync = _usageSync;
    if (!mounted ||
        sync == null ||
        (_usageRevision == sync.aiUsageRevision &&
            _usageToken == sync.authToken)) {
      return;
    }
    setState(() => _reloadUsage(sync));
  }

  @override
  void dispose() {
    _usageSync?.removeListener(_onUsageChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final settings = SettingsScope.of(context);
    final sync = SyncScope.of(context);
    final memory = AssistantMemoryScope.maybeOf(context);
    final plan = planById(settings.selectedPlanId);
    final ai = !settings.noAi;
    return FutureBuilder<AiServerStatus?>(
      future: _status,
      builder: (context, snap) {
        final status = snap.data;
        final loading = snap.connectionState != ConnectionState.done;
        final shared = status?.shared;
        final fractions = [
          if (status != null && shared != null) ...[
            shared.fiveHourPct / 100,
            shared.weeklyPct / 100,
            if (status.webSearchLimit > 0)
              status.webSearchUsed / status.webSearchLimit,
          ],
        ];
        final peak = fractions.fold<double>(0, (a, b) => b > a ? b : a);
        final headline = peak >= 1
            ? t.assistantUsageHeadlineOut
            : peak >= 0.8
            ? t.assistantUsageHeadlineClose
            : peak >= 0.5
            ? t.assistantUsageHeadlineOnTrack
            : t.assistantUsageHeadlinePlenty;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: Text(
                    t.assistantYourUsage,
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  plan.name,
                  style: TextStyle(color: luma.textMuted, fontSize: 14),
                ),
              ],
            ),
            const SizedBox(height: 26),
            if (ai && status != null)
              Text(
                headline,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                ),
              ),
            const SizedBox(height: 14),
            Divider(height: 1, color: luma.border),
            const SizedBox(height: 10),
            if (!ai)
              const SizedBox.shrink()
            else if (loading)
              const _Loading()
            else if (status == null || shared == null)
              _Note(
                sync.serverReady
                    ? t.assistantUsageUnavailable
                    : t.settingsUsageSignedOut,
              )
            else ...[
              _LimitRow(
                label: t.assistantUsageCurrentSession,
                caption: _resetCaption(
                  context,
                  shared.fiveHourResetsAt,
                  longWeekday: false,
                  fallback: t.assistantUsageRollingFiveHours,
                ),
                help: _drainNote(status, plan.id),
                fraction: shared.fiveHourPct / 100,
                trailing: t.assistantUsagePercentUsed(shared.fiveHourPct),
              ),
              _LimitRow(
                label: t.assistantUsageThisWeek,
                caption: _resetCaption(
                  context,
                  shared.weeklyResetsAt,
                  longWeekday: true,
                  fallback: t.assistantUsageRollingWeek,
                ),
                fraction: shared.weeklyPct / 100,
                trailing: t.assistantUsagePercentUsed(shared.weeklyPct),
              ),
              if (status.webSearchLimit > 0 || status.aiCheckLimit > 0)
                _Section(
                  title: t.settingsUsageExtras,
                  children: [
                    if (status.webSearchLimit > 0)
                      _LimitRow(
                        label: t.assistantUsageWebSearch,
                        caption: t.assistantUsageRollingWeek,
                        fraction: status.webSearchUsed / status.webSearchLimit,
                        trailing: t.assistantUsageCountOf(
                          status.webSearchUsed,
                          status.webSearchLimit,
                        ),
                      ),
                    if (status.aiCheckLimit > 0)
                      _LimitRow(
                        label: t.settingsUsageAiChecks,
                        caption: t.assistantUsageRollingWeek,
                        fraction: status.aiCheckUsed / status.aiCheckLimit,
                        trailing: t.assistantUsageCountOf(
                          status.aiCheckUsed,
                          status.aiCheckLimit,
                        ),
                      ),
                  ],
                ),
            ],
            _Section(
              title: t.assistantUsageStorage,
              children: [
                if (sync.account case final account?)
                  _LimitRow(
                    label: t.assistantUsageServerStorage,
                    caption: t.assistantUsageStorageOf(
                      formatStorageBytes(account.usedBytes),
                      formatStorageBytes(account.quotaBytes),
                    ),
                    fraction: account.quotaBytes == 0
                        ? 0
                        : account.usedBytes / account.quotaBytes,
                    trailing: t.assistantUsagePercentUsed(
                      account.quotaBytes == 0
                          ? 0
                          : (account.usedBytes * 100 / account.quotaBytes)
                                .round(),
                    ),
                  ),
                if (ai)
                  _ValueRow(
                  label: t.assistantUsageMemoryStorage,
                  caption: t.assistantUsageMemoryStorageCaption,
                  value: formatStorageBytes(memory?.approximateBytes ?? 0),
                ),
              ],
            ),
            if (ai && status != null) _Credits(balance: status.creditBalance),
            if (widget.onOpenPlugin case final open? when ai)
              StreamBuilder<List<InstalledPluginRecord>>(
                stream: PluginScope.of(context).watchInstalled(),
                builder: (context, installed) {
                  final hasPlugin = (installed.data ?? const []).any(
                    (p) => p.pluginId == _aiUsagePluginId,
                  );
                  if (!hasPlugin) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 36),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: LumaGhostButton(
                        label: t.assistantDetailedBreakdown,
                        icon: Icons.query_stats_rounded,
                        onTap: () => open(_aiUsagePluginId),
                      ),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

/// "Resets Tue 4:10 AM" (the weekday spelled out for the weekly limit, left
/// off when the reset is later today), or [fallback] when the server didn't
/// say — an older server, or a window with nothing in it.
String _resetCaption(
  BuildContext context,
  DateTime? at, {
  required bool longWeekday,
  required String fallback,
}) {
  final now = DateTime.now();
  if (at == null || !at.isAfter(now)) return fallback;
  final local = at.toLocal();
  final locale = Localizations.localeOf(context).toLanguageTag();
  final sameDay =
      local.year == now.year &&
      local.month == now.month &&
      local.day == now.day;
  final format = sameDay
      ? DateFormat.jm(locale)
      : (longWeekday ? DateFormat.EEEE(locale) : DateFormat.E(locale)).add_jm();
  return L.of(context).settingsUsageResetsAt(format.format(local));
}

/// "Nebula ×1.5 · Pulsar ×2.5": how much faster each better mode drains the
/// one shared allowance than Aurora. Null when the server reports no weights.
String? _drainNote(AiServerStatus status, String planId) {
  final parts = [
    for (final mode in AiMode.values)
      if (mode.availableForPlan(planId) &&
          (status.modeWeights[mode.name] ?? 1) != 1)
        '${mode.baseName} ×${formatAiModeWeight(status.modeWeights[mode.name]!)}',
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// A titled group further down the page, set apart by whitespace alone.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 34),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: TextStyle(
            color: context.luma.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        ...children,
      ],
    ),
  );
}

/// One limit: its name and reset on the left, a thin rounded bar across
/// the middle and "12% used" on the right — stacked on narrow screens.
/// [help] adds an ⓘ whose tooltip explains the limit.
class _LimitRow extends StatelessWidget {
  const _LimitRow({
    required this.label,
    required this.caption,
    required this.fraction,
    required this.trailing,
    this.help,
  });

  final String label;
  final String caption;
  final double fraction;
  final String trailing;
  final String? help;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final value = fraction.clamp(0.0, 1.0);
    final color = value >= 0.9
        ? luma.danger
        : value >= 0.75
        ? luma.warning
        : luma.accent;
    final bar = ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: LinearProgressIndicator(
        value: value,
        minHeight: 5,
        backgroundColor: value == 0
            ? luma.border
            : color.withValues(alpha: 0.14),
        color: color,
      ),
    );
    final labels = _Labels(label: label, caption: caption, help: help);
    final trailingText = Text(
      trailing,
      textAlign: TextAlign.right,
      style: TextStyle(
        color: value >= 0.9 ? luma.danger : luma.textSecondary,
        fontSize: 14,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: labels),
                    const SizedBox(width: 12),
                    trailingText,
                  ],
                ),
                const SizedBox(height: 12),
                bar,
              ],
            );
          }
          return Row(
            children: [
              SizedBox(width: constraints.maxWidth * 0.3, child: labels),
              const SizedBox(width: 24),
              Expanded(child: bar),
              const SizedBox(width: 32),
              SizedBox(width: 110, child: trailingText),
            ],
          );
        },
      ),
    );
  }
}

class _Labels extends StatelessWidget {
  const _Labels({required this.label, required this.caption, this.help});

  final String label;
  final String caption;
  final String? help;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (help != null) ...[
              const SizedBox(width: 6),
              Tooltip(
                message: help!,
                child: Icon(
                  Icons.info_outline_rounded,
                  size: 15,
                  color: luma.textMuted,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 5),
        Text(caption, style: TextStyle(color: luma.textMuted, fontSize: 13)),
      ],
    );
  }
}

class _ValueRow extends StatelessWidget {
  const _ValueRow({
    required this.label,
    required this.caption,
    required this.value,
  });

  final String label;
  final String caption;
  final String value;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        children: [
          Expanded(
            child: _Labels(label: label, caption: caption),
          ),
          const SizedBox(width: 16),
          Text(
            value,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Usage credits": the purchased tokens left, which the server spends on
/// its own once a plan limit runs out, with the way to get more.
class _Credits extends StatelessWidget {
  const _Credits({required this.balance});

  final int balance;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.settingsUsageCredits,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      t.settingsUsageCreditsSub,
                      style: TextStyle(color: luma.textMuted, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Text(
                t.settingsUsageCreditsTokens(compactTokens(balance)),
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            children: [
              Text(
                t.settingsUsageCreditsNote,
                style: TextStyle(color: luma.textMuted, fontSize: 13.5),
              ),
              InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const PlanSelectionPage()),
                ),
                child: Text(
                  t.settingsUsageCreditsGet,
                  style: TextStyle(
                    color: luma.accent,
                    fontSize: 13.5,
                    decoration: TextDecoration.underline,
                    decorationColor: luma.accent,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Text(
      text,
      style: TextStyle(color: context.luma.textMuted, fontSize: 13.5),
    ),
  );
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 20),
    child: Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    ),
  );
}
