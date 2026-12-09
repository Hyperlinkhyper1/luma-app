import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../finance/data/database.dart';
import '../../finance/finance_repository.dart';
import '../../finance/finance_scope.dart';
import '../../finance/logic/finance_logic.dart';
import '../../l10n/app_localizations.dart';
import '../../settings/settings_scope.dart';
import '../../theme/luma_theme.dart';
import '../notes/notes_repository.dart';
import 'dashboard_tile_logic.dart';

const _hidden = '••••••';

bool _hideAmounts(BuildContext context) =>
    context
        .dependOnInheritedWidgetOfExactType<SettingsScope>()
        ?.notifier
        ?.hideAmounts ??
    false;

/// Rebuilds once the calendar day changes, for tiles that only care about
/// the date. A single timer aimed at the next midnight rather than a ticker.
mixin _MidnightRefresh<T extends StatefulWidget> on State<T> {
  Timer? _midnight;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  void _schedule() {
    final now = DateTime.now();
    final next = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(next.difference(now) + const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(() {});
      _schedule();
    });
  }

  @override
  void dispose() {
    _midnight?.cancel();
    super.dispose();
  }
}

class DashboardCalendarTile extends StatefulWidget {
  const DashboardCalendarTile({super.key});
  @override
  State<DashboardCalendarTile> createState() => _DashboardCalendarTileState();
}

class _DashboardCalendarTileState extends State<DashboardCalendarTile>
    with _MidnightRefresh {
  @override
  Widget build(BuildContext context) {
    final material = MaterialLocalizations.of(context);
    final palette = context.luma;
    final now = DateTime.now();
    final first = material.firstDayOfWeekIndex;
    final offset = monthGridOffset(now.year, now.month, first);
    final days = DateUtils.getDaysInMonth(now.year, now.month);
    final weeks = ((offset + days) / 7).ceil();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          material.formatMonthYear(now),
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Center(
                  child: Text(
                    material.narrowWeekdays[(first + i) % 7],
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: palette.textMuted,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Expanded(
          child: Column(
            children: [
              for (var week = 0; week < weeks; week++)
                Expanded(
                  child: Row(
                    children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(
                          child: _dayCell(
                            context,
                            week * 7 + i - offset + 1,
                            days,
                            now.day,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dayCell(BuildContext context, int day, int days, int today) {
    if (day < 1 || day > days) return const SizedBox.shrink();
    final palette = context.luma;
    final isToday = day == today;
    return Padding(
      padding: const EdgeInsets.all(1.5),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isToday ? palette.accent : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '$day',
            style: TextStyle(
              fontSize: 12,
              fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
              color: isToday
                  ? palette.onAccent
                  : day < today
                  ? palette.textMuted
                  : palette.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class DashboardCountdownTile extends StatefulWidget {
  const DashboardCountdownTile({super.key, this.date, this.label});
  final DateTime? date;
  final String? label;
  @override
  State<DashboardCountdownTile> createState() => _DashboardCountdownTileState();
}

class _DashboardCountdownTileState extends State<DashboardCountdownTile>
    with _MidnightRefresh {
  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final date = widget.date;
    if (date == null) return Text(t.homeCountdownEmpty);
    final palette = context.luma;
    final days = daysUntil(date, DateTime.now());
    final label = widget.label?.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.bottomLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  if (days != 0)
                    Text(
                      '${days.abs()}',
                      style: TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1.5,
                        color: palette.accent,
                      ),
                    ),
                  if (days != 0) const SizedBox(width: 8),
                  Text(
                    days == 0
                        ? t.homeCountdownToday
                        : days > 0
                        ? t.homeCountdownDaysLeft(days)
                        : t.homeCountdownDaysAgo(-days),
                    style: TextStyle(
                      fontSize: days == 0 ? 28 : 15,
                      fontWeight: FontWeight.w800,
                      color: days == 0 ? palette.accent : palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          [
            if (label.isNotEmpty) label,
            MaterialLocalizations.of(context).formatMediumDate(date),
          ].join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: palette.textSecondary, fontSize: 12),
        ),
      ],
    );
  }
}

class DashboardStickyTile extends StatelessWidget {
  const DashboardStickyTile({super.key, this.text});
  final String? text;
  @override
  Widget build(BuildContext context) {
    final value = text?.trim() ?? '';
    if (value.isEmpty) return Text(L.of(context).homeStickyEmpty);
    return SingleChildScrollView(
      child: SelectableText(
        value,
        style: TextStyle(
          fontSize: 16,
          height: 1.45,
          fontWeight: FontWeight.w600,
          color: context.luma.textPrimary,
        ),
      ),
    );
  }
}

class DashboardTimeProgressTile extends StatefulWidget {
  const DashboardTimeProgressTile({super.key});
  @override
  State<DashboardTimeProgressTile> createState() =>
      _DashboardTimeProgressTileState();
}

class _DashboardTimeProgressTileState extends State<DashboardTimeProgressTile> {
  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final palette = context.luma;
    final progress = periodProgress(
      DateTime.now(),
      firstDayOfWeekIndex: MaterialLocalizations.of(
        context,
      ).firstDayOfWeekIndex,
    );
    final rows = [
      (t.homeProgressDay, progress.day, palette.warning),
      (t.homeProgressWeek, progress.week, palette.accent),
      (t.homeProgressMonth, progress.month, palette.success),
      (t.homeProgressYear, progress.year, palette.danger),
    ];
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (label, value, color) in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        '${(value * 100).floor()}%',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: value,
                      minHeight: 7,
                      color: color,
                      backgroundColor: color.withValues(alpha: .15),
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

class _StopwatchRuntime {
  final watch = Stopwatch();
  final laps = <Duration>[];
}

final _stopwatches = <String, _StopwatchRuntime>{};

class DashboardStopwatchTile extends StatefulWidget {
  const DashboardStopwatchTile({super.key, required this.id});
  final String id;
  @override
  State<DashboardStopwatchTile> createState() => _DashboardStopwatchTileState();
}

class _DashboardStopwatchTileState extends State<DashboardStopwatchTile> {
  Timer? _ticker;

  _StopwatchRuntime get _runtime =>
      _stopwatches.putIfAbsent(widget.id, _StopwatchRuntime.new);

  @override
  void initState() {
    super.initState();
    if (_runtime.watch.isRunning) _tick();
  }

  void _tick() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (mounted) setState(() {});
    });
  }

  void _toggle() {
    setState(() {
      if (_runtime.watch.isRunning) {
        _runtime.watch.stop();
        _ticker?.cancel();
      } else {
        _runtime.watch.start();
        _tick();
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  static String _format(Duration d) {
    final minutes = d.inMinutes.toString().padLeft(2, '0');
    final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
    final tenths = (d.inMilliseconds % 1000) ~/ 100;
    final hours = d.inHours;
    return hours > 0
        ? '$hours:${(d.inMinutes % 60).toString().padLeft(2, '0')}:$seconds'
        : '$minutes:$seconds.$tenths';
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final palette = context.luma;
    final runtime = _runtime;
    final running = runtime.watch.isRunning;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _format(runtime.watch.elapsed),
            style: TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.5,
              color: palette.accent,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FilledButton.icon(
                onPressed: _toggle,
                icon: Icon(running ? Icons.pause : Icons.play_arrow),
                label: Text(running ? t.commonPause : t.commonStart),
              ),
              if (running)
                OutlinedButton(
                  onPressed: () => setState(
                    () => runtime.laps.insert(0, runtime.watch.elapsed),
                  ),
                  child: Text(t.homeStopwatchLap),
                )
              else
                TextButton(
                  onPressed: runtime.watch.elapsed == Duration.zero
                      ? null
                      : () => setState(() {
                          runtime.watch.reset();
                          runtime.laps.clear();
                        }),
                  child: Text(t.commonReset),
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < math.min(runtime.laps.length, 5); i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      t.homeStopwatchLapNumber(runtime.laps.length - i),
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Text(
                    _format(runtime.laps[i]),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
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

class DashboardRecentNotesTile extends StatelessWidget {
  const DashboardRecentNotesTile({super.key, required this.onOpen});
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: NotesRepository.instance,
    builder: (context, _) {
      final t = L.of(context);
      final palette = context.luma;
      final notes = [...NotesRepository.instance.notes]
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      if (notes.isEmpty) return Text(t.homeRecentNotesEmpty);
      final material = MaterialLocalizations.of(context);
      return ListView(
        padding: EdgeInsets.zero,
        children: [
          for (final note in notes.take(6))
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Icon(
                      Icons.description_outlined,
                      size: 18,
                      color: palette.warning,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            note.title.isEmpty
                                ? t.homeUntitledNote
                                : note.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          if (note.content.trim().isNotEmpty)
                            Text(
                              note.content.trim().split('\n').first,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      material.formatShortMonthDay(note.updatedAt),
                      style: TextStyle(color: palette.textMuted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// The finance repository when Finance is wired into this tree, else a note
/// saying so. Shared by every money tile so a missing scope never throws.
Widget _withFinance(
  BuildContext context,
  Widget Function(FinanceRepository repo) builder,
) {
  final repo = context
      .dependOnInheritedWidgetOfExactType<FinanceScope>()
      ?.repository;
  if (repo == null) return Text(L.of(context).homeConnectFinancesSummary);
  return builder(repo);
}

Widget _loading(AsyncSnapshot<Object?> snapshot, BuildContext context) =>
    snapshot.hasError
    ? Text(L.of(context).homeCouldNotLoadFinances)
    : const Center(child: CircularProgressIndicator());

class DashboardPotGoalsTile extends StatelessWidget {
  const DashboardPotGoalsTile({super.key});
  @override
  Widget build(BuildContext context) => _withFinance(
    context,
    (repo) => StreamBuilder<List<Pot>>(
      stream: repo.watchPots(),
      builder: (context, pots) => StreamBuilder<List<FinanceTransaction>>(
        stream: repo.watchTransactions(),
        builder: (context, txns) {
          if (!pots.hasData || !txns.hasData) {
            return _loading(pots.hasError ? pots : txns, context);
          }
          final t = L.of(context);
          final hide = _hideAmounts(context);
          final palette = context.luma;
          final balances = computeBalances(txns.data!);
          final goals = pots.data!
              .where((p) => (p.goalCents ?? 0) > 0)
              .toList();
          if (goals.isEmpty) return Text(t.homePotGoalsEmpty);
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              for (final pot in goals)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Builder(
                    builder: (context) {
                      final saved = balances.balanceForPot(pot.id);
                      final goal = pot.goalCents!;
                      final color = Color(pot.colorValue);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  pot.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              Text(
                                hide
                                    ? _hidden
                                    : t.homePotGoalProgress(
                                        context.financeMoney.formatCents(saved),
                                        context.financeMoney.formatCents(goal),
                                      ),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: (saved / goal).clamp(0.0, 1.0),
                              minHeight: 7,
                              color: color,
                              backgroundColor: color.withValues(alpha: .15),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

class DashboardTopSpendingTile extends StatelessWidget {
  const DashboardTopSpendingTile({super.key});
  @override
  Widget build(BuildContext context) => _withFinance(
    context,
    (repo) => StreamBuilder<List<Category>>(
      stream: repo.watchCategories(),
      builder: (context, categories) => StreamBuilder<List<FinanceTransaction>>(
        stream: repo.watchTransactions(),
        builder: (context, txns) {
          if (!categories.hasData || !txns.hasData) {
            return _loading(categories.hasError ? categories : txns, context);
          }
          final t = L.of(context);
          final palette = context.luma;
          final hide = _hideAmounts(context);
          final byId = {for (final c in categories.data!) c.id: c};
          final totals = spendingByCategory(txns.data!, DateTime.now());
          if (totals.isEmpty) return Text(t.homeTopSpendingEmpty);
          final top = totals.first.value;
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              for (final entry in totals.take(6))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Builder(
                    builder: (context) {
                      final category = byId[entry.key];
                      final color = category == null
                          ? palette.textMuted
                          : Color(category.colorValue);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  category?.name ??
                                      t.homeTopSpendingUncategorized,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              Text(
                                hide
                                    ? _hidden
                                    : context.financeMoney.formatCents(
                                        entry.value,
                                      ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          LayoutBuilder(
                            builder: (context, constraints) => Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                height: 7,
                                width: math.max(
                                  6,
                                  constraints.maxWidth * entry.value / top,
                                ),
                                decoration: BoxDecoration(
                                  color: color,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

class DashboardUpcomingBillsTile extends StatelessWidget {
  const DashboardUpcomingBillsTile({super.key});
  @override
  Widget build(BuildContext context) => _withFinance(
    context,
    (repo) => StreamBuilder<List<RecurringRule>>(
      stream: repo.watchRecurring(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return _loading(snapshot, context);
        final t = L.of(context);
        final palette = context.luma;
        final hide = _hideAmounts(context);
        final now = DateTime.now();
        final rules = snapshot.data!
            .where((r) => r.active && r.kind == TxnKind.expense)
            .toList();
        if (rules.isEmpty) return Text(t.homeBillsEmpty);
        final locale = Localizations.localeOf(context).toString();
        return ListView(
          padding: EdgeInsets.zero,
          children: [
            for (final rule in rules.take(6))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Builder(
                  builder: (context) {
                    final days = daysUntil(rule.nextDue, now);
                    final urgent = days <= 1;
                    return Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: (urgent ? palette.danger : palette.accent)
                                .withValues(alpha: .14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '${rule.nextDue.day}',
                                style: TextStyle(
                                  fontSize: 14,
                                  height: 1,
                                  fontWeight: FontWeight.w900,
                                  color: urgent
                                      ? palette.danger
                                      : palette.accent,
                                ),
                              ),
                              Text(
                                DateFormat.MMM(
                                  locale,
                                ).format(rule.nextDue).toUpperCase(),
                                style: TextStyle(
                                  fontSize: 8,
                                  fontWeight: FontWeight.w800,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                rule.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                days < 0
                                    ? t.homeBillOverdue
                                    : t.homeBillDueIn(days),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: days < 0
                                      ? palette.danger
                                      : palette.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          hide
                              ? _hidden
                              : context.financeMoney.formatCents(
                                  rule.amountCents,
                                ),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
          ],
        );
      },
    ),
  );
}

class DashboardCashFlowTile extends StatelessWidget {
  const DashboardCashFlowTile({super.key});
  @override
  Widget build(BuildContext context) => _withFinance(
    context,
    (repo) => StreamBuilder<List<FinanceTransaction>>(
      stream: repo.watchTransactions(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return _loading(snapshot, context);
        final t = L.of(context);
        final palette = context.luma;
        final months = monthlyCashFlow(snapshot.data!, DateTime.now());
        final locale = Localizations.localeOf(context).toString();
        Widget legend(Color color, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(fontSize: 11, color: palette.textSecondary),
            ),
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                legend(palette.success, t.homeCashFlowIn),
                const SizedBox(width: 12),
                legend(palette.danger, t.homeCashFlowOut),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: CustomPaint(
                painter: CashFlowBarsPainter(
                  [
                    for (final m in months)
                      (m.incomeCents.toDouble(), m.spendingCents.toDouble()),
                  ],
                  income: palette.success,
                  spending: palette.danger,
                  baseline: palette.border,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                for (final m in months)
                  Expanded(
                    child: Text(
                      DateFormat.MMM(locale).format(m.month),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      style: TextStyle(fontSize: 10, color: palette.textMuted),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    ),
  );
}

/// Paired income/spending bars, one pair per slot, scaled to the tallest bar.
/// Also draws the miniature in the Add tile picker.
class CashFlowBarsPainter extends CustomPainter {
  CashFlowBarsPainter(
    this.values, {
    required this.income,
    required this.spending,
    required this.baseline,
  });
  final List<(double, double)> values;
  final Color income, spending, baseline;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final top = values.fold<double>(
      0,
      (m, v) => math.max(m, math.max(v.$1, v.$2)),
    );
    final slot = size.width / values.length;
    final bar = math.min(slot * .3, 18.0);
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      Paint()
        ..color = baseline
        ..strokeWidth = 1,
    );
    if (top <= 0) return;
    for (var i = 0; i < values.length; i++) {
      final center = slot * i + slot / 2;
      for (final (value, color, dx) in [
        (values[i].$1, income, -bar - 1),
        (values[i].$2, spending, 1.0),
      ]) {
        final h = size.height * value / top;
        if (h <= 0) continue;
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(center + dx, size.height - h, bar, h),
            topLeft: Radius.circular(bar / 3),
            topRight: Radius.circular(bar / 3),
          ),
          Paint()..color = color,
        );
      }
    }
  }

  @override
  bool shouldRepaint(CashFlowBarsPainter old) =>
      old.values != values ||
      old.income != income ||
      old.spending != spending ||
      old.baseline != baseline;
}
