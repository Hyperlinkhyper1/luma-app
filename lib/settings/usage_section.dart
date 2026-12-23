import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../account/plan.dart';
import '../account/plan_selection_page.dart';
import '../app/widgets.dart';
import '../features/chat/account/assistant_panels.dart';
import '../features/chat/assistant_effort.dart';
import '../features/chat/memory/assistant_memory_repository.dart';
import '../features/chat/memory/assistant_memory_scope.dart';
import '../features/chat/providers/ai_modes.dart';
import '../features/chat/providers/ai_usage.dart';
import '../features/chat/widgets/assistant_effort_menu.dart';
import '../features/plugins/plugin_repository.dart';
import '../features/plugins/plugin_scope.dart';
import '../l10n/app_localizations.dart';
import '../sync/sync_api.dart';
import '../sync/sync_scope.dart';
import '../sync/sync_service.dart';
import '../theme/luma_theme.dart';
import 'settings_scope.dart';

const _aiUsagePluginId = 'ai-usage';

/// The shared Usage view in Settings and the Assistant account menu.
class UsageSection extends StatefulWidget {
  const UsageSection({super.key, this.onOpenPlugin});

  final ValueChanged<String>? onOpenPlugin;

  @override
  State<UsageSection> createState() => _UsageSectionState();
}

class _UsageSectionState extends State<UsageSection> {
  Future<AiServerStatus?>? _status;
  SyncService? _sync;
  RemoteAccount? _account;
  ({bool ready, String? token, int revision})? _request;
  bool _aiEnabled = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final sync = SyncScope.of(context);
    if (!identical(_sync, sync)) {
      _sync?.removeListener(_onUsageChanged);
      _sync = sync;
      sync.addListener(_onUsageChanged);
      _request = null;
    }
    _aiEnabled = !SettingsScope.of(context).noAi;
    _refresh(sync);
  }

  bool _refresh(SyncService sync) {
    final account = sync.serverReady ? sync.account : null;
    final accountChanged = !identical(account, _account);
    _account = account;
    final request = (
      ready: _aiEnabled && sync.serverReady,
      token: sync.authToken,
      revision: sync.aiUsageRevision,
    );
    if (request == _request) return accountChanged;
    _request = request;
    _status = request.ready ? sync.aiStatus() : null;
    return true;
  }

  void _onUsageChanged() {
    if (mounted && _refresh(_sync!)) setState(() {});
  }

  @override
  void dispose() {
    _sync?.removeListener(_onUsageChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final settings = SettingsScope.of(context);
    final memory = AssistantMemoryScope.maybeOf(context);
    final plan = planById(settings.selectedPlanId);
    final account = _account;
    final memoryBytes =
        account?.collections[kAssistantMemoryCollectionId]?.size ??
        memory?.approximateBytes ??
        0;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final integers = NumberFormat.decimalPattern(locale);

    return FutureBuilder<AiServerStatus?>(
      future: _status,
      builder: (context, snapshot) {
        final loading = snapshot.connectionState == ConnectionState.waiting;
        final status = loading || !_aiEnabled || !_sync!.serverReady
            ? null
            : snapshot.data;
        final shared = status?.shared;
        final storage = _UsageCard(
          title: t.assistantUsageStorage,
          children: [
            if (account != null)
              _Quota(
                label: t.assistantUsageServerStorage,
                remaining: t.assistantUsageAmountRemaining(
                  formatStorageBytes(
                    (account.quotaBytes - account.usedBytes).clamp(
                      0,
                      account.quotaBytes,
                    ),
                  ),
                ),
                details: [
                  t.assistantUsageStorageOf(
                    formatStorageBytes(account.usedBytes),
                    formatStorageBytes(account.quotaBytes),
                  ),
                ],
                fraction: account.quotaBytes > 0
                    ? account.usedBytes / account.quotaBytes
                    : 0,
              ),
            if (account != null && _aiEnabled)
              Divider(height: 22, color: luma.border),
            if (_aiEnabled)
              _UsageValue(
                label: t.assistantUsageMemoryStorage,
                value: formatStorageBytes(memoryBytes),
              ),
            if (account == null && !_aiEnabled)
              _UsageNote(t.settingsUsageSignedOut),
          ],
        );
        final hasExtras =
            status != null &&
            (status.webSearchLimit > 0 || status.aiCheckLimit > 0);

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      t.assistantYourUsage,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: luma.accent.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        child: Text(
                          plan.name,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_aiEnabled) ...[
                  _UsageCard(
                    title: t.assistantUsageLumaAi,
                    children: [
                      if (loading)
                        const LinearProgressIndicator(minHeight: 4)
                      else if (shared == null)
                        _UsageNote(
                          _sync!.serverReady
                              ? t.assistantUsageUnavailable
                              : t.settingsUsageSignedOut,
                        )
                      else
                        _UsagePair(
                          breakpoint: 560,
                          first: _allowance(
                            context,
                            label: t.assistantUsageCurrentSession,
                            percentage: shared.fiveHourPct,
                            window: t.assistantUsageRollingFiveHours,
                            clearsAt: shared.fiveHourResetsAt,
                          ),
                          second: _allowance(
                            context,
                            label: t.assistantUsageThisWeek,
                            percentage: shared.weeklyPct,
                            window: t.assistantUsageRollingWeek,
                            clearsAt: shared.weeklyResetsAt,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                if (hasExtras)
                  _UsagePair(
                    first: _UsageCard(
                      title: t.settingsUsageExtras,
                      subtitle: t.assistantUsageRollingWeek,
                      children: [
                        if (status.webSearchLimit > 0)
                          _included(
                            t,
                            integers,
                            t.assistantUsageWebSearch,
                            status.webSearchUsed,
                            status.webSearchLimit,
                          ),
                        if (status.webSearchLimit > 0 && status.aiCheckLimit > 0)
                          Divider(height: 22, color: luma.border),
                        if (status.aiCheckLimit > 0)
                          _included(
                            t,
                            integers,
                            t.settingsUsageAiChecks,
                            status.aiCheckUsed,
                            status.aiCheckLimit,
                          ),
                      ],
                    ),
                    second: storage,
                  )
                else
                  storage,
                if (status != null) ...[
                  const SizedBox(height: 12),
                  _UsageCard(
                    title: t.settingsUsageCredits,
                    value: t.settingsUsageCreditsTokens(
                      integers.format(status.creditBalance),
                    ),
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _UsageNote(t.settingsUsageCreditsNote),
                          TextButton(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const PlanSelectionPage(),
                              ),
                            ),
                            child: Text(t.settingsUsageCreditsGet),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
                if (_aiEnabled) ...[
                  const SizedBox(height: 12),
                  _UsageBreakdown(
                    status: status,
                    planId: plan.id,
                    messages: settings.modelUsage,
                    integers: integers,
                    onOpenPlugin: widget.onOpenPlugin,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

Widget _allowance(
  BuildContext context, {
  required String label,
  required int percentage,
  required String window,
  required DateTime? clearsAt,
}) {
  final t = L.of(context);
  final used = percentage.clamp(0, 100);
  final now = DateTime.now();
  final local = clearsAt?.toLocal();
  final locale = Localizations.localeOf(context).toLanguageTag();
  return _Quota(
    label: label,
    remaining: t.assistantUsagePercentRemaining(100 - used),
    fraction: used / 100,
    details: [
      '${t.assistantUsagePercentUsed(used)} · $window',
      if (local != null && local.isAfter(now))
        t.assistantUsageClearsAt(
          (DateUtils.isSameDay(now, local)
                  ? DateFormat.jm(locale)
                  : DateFormat.EEEE(locale).add_jm())
              .format(local),
        ),
    ],
  );
}

Widget _included(L t, NumberFormat integers, String label, int used, int limit) {
  return _UsageValue(
    label: label,
    caption: t.assistantUsageCountOf(used, limit),
    value: t.assistantUsageAmountRemaining(
      integers.format((limit - used).clamp(0, limit)),
    ),
  );
}

class _UsagePair extends StatelessWidget {
  const _UsagePair({
    required this.first,
    required this.second,
    this.breakpoint = 620,
  });

  final Widget first;
  final Widget second;
  final double breakpoint;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= breakpoint) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: first),
                const SizedBox(width: 12),
                Expanded(child: second),
              ],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: 14), second],
        );
      },
    );
  }
}

class _UsageCard extends StatelessWidget {
  const _UsageCard({
    required this.title,
    required this.children,
    this.subtitle,
    this.value,
  });

  final String title;
  final String? subtitle;
  final String? value;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LumaCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _UsageValue(
            label: title,
            caption: subtitle,
            value: value,
            heading: true,
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

class _Quota extends StatelessWidget {
  const _Quota({
    required this.label,
    required this.remaining,
    required this.details,
    required this.fraction,
  });

  final String label;
  final String remaining;
  final List<String> details;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final value = fraction.clamp(0.0, 1.0);
    final color = value >= 1
        ? luma.danger
        : value >= 0.8
        ? luma.warning
        : luma.accent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _UsageValue(label: label, value: remaining),
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: value,
              minHeight: 6,
              color: color,
              backgroundColor: luma.border,
            ),
          ),
        ),
        const SizedBox(height: 6),
        for (final detail in details) _UsageNote(detail),
      ],
    );
  }
}

class _UsageValue extends StatelessWidget {
  const _UsageValue({
    required this.label,
    this.caption,
    this.value,
    this.heading = false,
  });

  final String label;
  final String? caption;
  final String? value;
  final bool heading;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: heading,
                child: Text(
                  label,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: heading ? 16 : 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (caption != null) ...[
                const SizedBox(height: 3),
                _UsageNote(caption!),
              ],
            ],
          ),
        ),
        if (value != null) ...[
          const SizedBox(width: 10),
          Flexible(
            flex: 2,
            child: Text(
              value!,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _UsageBreakdown extends StatelessWidget {
  const _UsageBreakdown({
    required this.status,
    required this.planId,
    required this.messages,
    required this.integers,
    required this.onOpenPlugin,
  });

  final AiServerStatus? status;
  final String planId;
  final Map<String, int> messages;
  final NumberFormat integers;
  final ValueChanged<String>? onOpenPlugin;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final shared = status?.shared;
    final modeRates = status?.modeWeights ?? const <String, double>{};
    final effortRates = status?.effortWeights ?? const <String, double>{};
    final rows = [
      for (final entry in kModelUsageEntries)
        if ((messages[entry.key] ?? 0) > 0)
          (name: entry.labelFor(status?.modeVersions ?? const {}), count: messages[entry.key]!),
    ]..sort((a, b) => b.count.compareTo(a.count));
    final decimal = NumberFormat('0.#', integers.locale);

    return LumaCard(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 14),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(
          t.assistantUsageBreakdown,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        children: [
          if (shared != null) ...[
            _UsageNote(t.assistantUsageSharedAllowance),
            if (shared.fiveHourLimit > 0 || shared.weeklyLimit > 0)
              const SizedBox(height: 10),
            if (shared.fiveHourLimit > 0)
              _UsageValue(
                label: t.assistantUsageCurrentSession,
                caption: t.assistantUsageUnitsOf(
                  integers.format(shared.fiveHourUsed),
                  integers.format(shared.fiveHourLimit),
                ),
              ),
            if (shared.weeklyLimit > 0) ...[
              const SizedBox(height: 8),
              _UsageValue(
                label: t.assistantUsageThisWeek,
                caption: t.assistantUsageUnitsOf(
                  integers.format(shared.weeklyUsed),
                  integers.format(shared.weeklyLimit),
                ),
              ),
            ],
            if (modeRates.isNotEmpty) ...[
              const SizedBox(height: 12),
              _UsageValue(label: t.assistantUsageModeRates, heading: true),
              const SizedBox(height: 4),
              _UsageNote([
                for (final mode in AiMode.values)
                  if (modeRates[mode.name] case final weight?
                      when mode.availableForPlan(planId))
                    '${mode.baseName} ${t.assistantUsageModeRate(decimal.format(weight))}',
              ].join(' · ')),
            ],
            if (effortRates.isNotEmpty) ...[
              const SizedBox(height: 12),
              _UsageValue(label: t.assistantEffortTitle, heading: true),
              const SizedBox(height: 4),
              _UsageNote([
                for (final effort in AssistantEffort.values)
                  if (effortRates[effort.name] case final weight?)
                    '${assistantEffortLabel(t, effort)} ${t.assistantUsageModeRate(decimal.format(weight))}',
              ].join(' · ')),
            ],
            if (status!.aiCheckLimit > 0 && status!.aiCheckExchangePct > 0) ...[
              const SizedBox(height: 12),
              _UsageNote(t.assistantUsageReviewExchange(status!.aiCheckExchangePct)),
            ],
            Divider(height: 24, color: luma.border),
          ],
          _UsageValue(
            label: t.assistantUsageByModel,
            caption: t.assistantUsageByModelSubtitle,
            heading: true,
          ),
          const SizedBox(height: 8),
          if (rows.isEmpty)
            _UsageNote(t.assistantUsageNoMessages)
          else
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _UsageValue(
                  label: row.name,
                  value: t.assistantUsageMessageCount(row.count),
                ),
              ),
          if (onOpenPlugin case final open?)
            StreamBuilder<List<InstalledPluginRecord>>(
              stream: PluginScope.of(context).watchInstalled(),
              builder: (context, snapshot) {
                final hasPlugin = (snapshot.data ?? const []).any(
                  (plugin) => plugin.pluginId == _aiUsagePluginId,
                );
                if (!hasPlugin) return const SizedBox.shrink();
                return Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => open(_aiUsagePluginId),
                    icon: const Icon(Icons.query_stats_rounded, size: 18),
                    label: Text(t.assistantAgentsOpenBuilder),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _UsageNote extends StatelessWidget {
  const _UsageNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(color: context.luma.textSecondary, fontSize: 12),
  );
}
