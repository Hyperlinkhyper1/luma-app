import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'alert_112.dart';
import 'alerts_112_repository.dart';

/// How a service looks; the colours match the dots in
/// `assets/alerts_112/map.js`.
({Color color, Color ink, IconData icon}) serviceStyle(AlertService service) =>
    switch (service) {
      AlertService.ambulance => (
        color: const Color(0xFFF5B700),
        ink: const Color(0xFF221E2E),
        icon: Icons.local_hospital_rounded,
      ),
      AlertService.fire => (
        color: const Color(0xFFE5383B),
        ink: Colors.white,
        icon: Icons.local_fire_department_rounded,
      ),
      AlertService.police => (
        color: const Color(0xFF2F6FED),
        ink: Colors.white,
        icon: Icons.shield_rounded,
      ),
      AlertService.helicopter => (
        color: const Color(0xFF9B5DE5),
        ink: Colors.white,
        icon: Icons.flight_rounded,
      ),
      AlertService.water => (
        color: const Color(0xFF0B9A9A),
        ink: Colors.white,
        icon: Icons.waves_rounded,
      ),
    };

String serviceName(L t, AlertService service) => switch (service) {
  AlertService.ambulance => t.alerts112Ambulance,
  AlertService.fire => t.alerts112Fire,
  AlertService.police => t.alerts112Police,
  AlertService.helicopter => t.alerts112Helicopter,
  AlertService.water => t.alerts112Water,
};

String? priorityName(L t, AlertPriority priority) => switch (priority) {
  AlertPriority.urgent => t.alerts112Urgent,
  AlertPriority.soon => t.alerts112Soon,
  AlertPriority.low => t.alerts112Low,
  AlertPriority.unknown => null,
};

/// The live status, the service filters and the list of alerts.
class AlertPanel extends StatelessWidget {
  const AlertPanel({
    super.key,
    required this.repository,
    required this.selectedId,
    required this.onSelect,
  });

  final Alerts112Repository repository;
  final String? selectedId;
  final ValueChanged<Alert112> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final alerts = repository.visibleAlerts;
    final counts = <AlertService, int>{};
    for (final alert in repository.alerts) {
      counts[alert.service] = (counts[alert.service] ?? 0) + 1;
    }
    final chips = [
      for (final service in AlertService.values)
        _ServiceChip(
          service: service,
          count: counts[service] ?? 0,
          shown: !repository.isHidden(service),
          onTap: () => repository.toggleService(service),
        ),
    ];
    return ColoredBox(
      color: luma.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: _Status(status: repository.status, count: alerts.length),
          ),
          if (context.isPhoneWidth)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(spacing: 8, children: chips),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(spacing: 8, runSpacing: 8, children: chips),
            ),
          const SizedBox(height: 10),
          Divider(height: 1, color: luma.border),
          Expanded(child: _list(context, alerts)),
          Divider(height: 1, color: luma.border),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              t.alerts112Footer,
              style: TextStyle(color: luma.textMuted, fontSize: 11.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(BuildContext context, List<Alert112> alerts) {
    final t = L.of(context);
    if (alerts.isEmpty) {
      if (repository.status == AlertFeedStatus.connecting) {
        return const Center(child: CircularProgressIndicator());
      }
      return LumaEmptyState(
        icon: Icons.notifications_none_rounded,
        title: t.alerts112EmptyTitle,
        subtitle: repository.alerts.isEmpty
            ? t.alerts112EmptyBody
            : t.alerts112AllHidden,
      );
    }
    final now = DateTime.now();
    return ListView.builder(
      itemCount: alerts.length,
      findChildIndexCallback: (key) {
        final id = (key as ValueKey<String>).value;
        final index = alerts.indexWhere((alert) => alert.id == id);
        return index < 0 ? null : index;
      },
      itemBuilder: (context, index) {
        final alert = alerts[index];
        return _AlertRow(
          key: ValueKey(alert.id),
          alert: alert,
          now: now,
          selected: alert.id == selectedId,
          onTap: () => onSelect(alert),
        );
      },
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.status, required this.count});

  final AlertFeedStatus status;
  final int count;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final (label, color) = switch (status) {
      AlertFeedStatus.connecting => (t.alerts112Connecting, luma.textMuted),
      AlertFeedStatus.live => (t.alerts112Live, luma.success),
      AlertFeedStatus.offline => (t.alerts112Offline, luma.danger),
    };
    return Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          t.alerts112Count(count),
          style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
        ),
      ],
    );
  }
}

class _ServiceChip extends StatelessWidget {
  const _ServiceChip({
    required this.service,
    required this.count,
    required this.shown,
    required this.onTap,
  });

  final AlertService service;
  final int count;
  final bool shown;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final name = serviceName(L.of(context), service);
    return Semantics(
      button: true,
      selected: shown,
      child: Material(
        color: shown ? luma.surfaceHover : Colors.transparent,
        shape: StadiumBorder(side: BorderSide(color: luma.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Opacity(
                  opacity: shown ? 1 : 0.35,
                  child: _ServiceBadge(service: service, size: 22),
                ),
                const SizedBox(width: 7),
                Text(
                  '$name  $count',
                  style: TextStyle(
                    color: shown ? luma.textPrimary : luma.textMuted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ServiceBadge extends StatelessWidget {
  const _ServiceBadge({required this.service, required this.size});

  final AlertService service;
  final double size;

  @override
  Widget build(BuildContext context) {
    final style = serviceStyle(service);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: style.color, shape: BoxShape.circle),
      child: Icon(style.icon, size: size * 0.62, color: style.ink),
    );
  }
}

/// One alert. A freshly arrived one unfolds into the list and glows in its
/// service's colour for a few seconds.
class _AlertRow extends StatefulWidget {
  const _AlertRow({
    super.key,
    required this.alert,
    required this.now,
    required this.selected,
    required this.onTap,
  });

  final Alert112 alert;
  final DateTime now;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_AlertRow> createState() => _AlertRowState();
}

class _AlertRowState extends State<_AlertRow>
    with SingleTickerProviderStateMixin {
  static const _freshFor = Duration(seconds: 8);

  late final _fresh = AnimationController(vsync: this, duration: _freshFor);
  late final _unfold = CurvedAnimation(
    parent: _fresh,
    curve: const Interval(0, 0.06, curve: Curves.easeOutCubic),
  );

  @override
  void initState() {
    super.initState();
    final arrived = widget.alert.arrivedAt;
    final isFresh =
        arrived != null && DateTime.now().difference(arrived) < _freshFor;
    if (isFresh) {
      _fresh.forward();
    } else {
      _fresh.value = 1;
    }
  }

  @override
  void dispose() {
    _unfold.dispose();
    _fresh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final glow = serviceStyle(widget.alert.service).color;
    return SizeTransition(
      sizeFactor: _unfold,
      alignment: Alignment.topCenter,
      child: AnimatedBuilder(
        animation: _fresh,
        builder: (context, child) => Material(
          color: Color.alphaBlend(
            glow.withValues(alpha: 0.3 * (1 - _fresh.value)),
            widget.selected ? luma.accentSubtle : luma.surface,
          ),
          child: child,
        ),
        child: InkWell(
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ServiceBadge(service: widget.alert.service, size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: _AlertText(
                    alert: widget.alert,
                    now: widget.now,
                    detailed: widget.selected,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

}

/// The details of an alert that was tapped on the map, shown on top of it.
class AlertCard extends StatelessWidget {
  const AlertCard({super.key, required this.alert, required this.onClose});

  final Alert112 alert;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Material(
      color: luma.surface,
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: luma.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 14, 0, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ServiceBadge(service: alert.service, size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _AlertText(
                      alert: alert,
                      now: DateTime.now(),
                      detailed: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            onPressed: onClose,
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: luma.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// What an alert says: its headline and age, and the rest when [detailed].
class _AlertText extends StatelessWidget {
  const _AlertText({
    required this.alert,
    required this.now,
    required this.detailed,
  });

  final Alert112 alert;
  final DateTime now;
  final bool detailed;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final minutes = now.difference(alert.time).inMinutes;
    final ago = minutes < 1
        ? t.alerts112JustNow
        : minutes < 60
        ? t.alerts112MinutesAgo(minutes)
        : t.alerts112HoursAgo(minutes ~/ 60);
    final priority = priorityName(t, alert.priority);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          alert.headline,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 13.5,
            height: 1.3,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: ago),
              if (priority != null) ...[
                const TextSpan(text: ' · '),
                TextSpan(
                  text: priority,
                  style: alert.priority == AlertPriority.urgent
                      ? TextStyle(
                          color: luma.danger,
                          fontWeight: FontWeight.w600,
                        )
                      : null,
                ),
              ],
            ],
          ),
          style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
        ),
        if (detailed) ..._details(context),
      ],
    );
  }

  List<Widget> _details(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final small = TextStyle(color: luma.textSecondary, fontSize: 12.5);
    final place = alert.place;
    return [
      const SizedBox(height: 8),
      Text(
        '${serviceName(t, alert.service)} · ${alert.location} · '
        '${DateFormat.Hm().format(alert.time.toLocal())}',
        style: small,
      ),
      if (place == null || !place.exact) ...[
        const SizedBox(height: 4),
        Text(
          place == null ? t.alerts112NoPlace : t.alerts112TownOnly,
          style: small,
        ),
      ],
      const SizedBox(height: 8),
      Text(
        t.alerts112Message,
        style: small.copyWith(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 2),
      SelectableText(
        alert.message,
        style: small.copyWith(color: luma.textPrimary),
      ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: luma.accent,
            padding: EdgeInsets.zero,
          ),
          onPressed: () =>
              launchUrl(alert.link, mode: LaunchMode.externalApplication),
          icon: const Icon(Icons.open_in_new_rounded, size: 15),
          label: Text(t.alerts112OpenSource),
        ),
      ),
    ];
  }
}
