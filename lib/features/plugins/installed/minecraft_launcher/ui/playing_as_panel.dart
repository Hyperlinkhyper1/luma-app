import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/active_launch_registry.dart';
import '../logic/session_stats.dart';
import '../minecraft_launcher_repository.dart';
import 'activity_page.dart';
import 'launcher_kit.dart';
import 'stats_import_dialog.dart';

/// The home page's right column: which account the game starts with (and a
/// switcher), what is running, playtime totals, and a way to the server
/// hosting page.
class PlayingAsPanel extends StatelessWidget {
  const PlayingAsPanel({
    super.key,
    required this.instances,
    required this.repository,
  });

  final List<McInstance> instances;
  final MinecraftLauncherRepository repository;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Container(
      width: 300,
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: luma.border)),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
        children: [
          _PanelLabel(t.mcLauncherPlayingAs),
          const SizedBox(height: 8),
          AccountSwitcher(repository: repository),
          ListenableBuilder(
            listenable: ActiveLaunchRegistry.instance,
            builder: (context, _) {
              final running = [
                for (final instance in instances)
                  if (ActiveLaunchRegistry.instance.isRunning(instance.id))
                    instance,
              ];
              if (running.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _PanelLabel(t.mcLauncherRunningNow),
                    const SizedBox(height: 8),
                    for (final instance in running)
                      _RunningRow(instance: instance),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 22),
          _PanelLabel(t.mcLauncherYourStats),
          const SizedBox(height: 8),
          _StatsCard(instances: instances, repository: repository),
          _WeekCard(repository: repository),
          const SizedBox(height: 22),
          const _HostingTeaser(),
        ],
      ),
    );
  }
}

class _PanelLabel extends StatelessWidget {
  const _PanelLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      color: context.luma.textSecondary,
      fontSize: 14,
      fontWeight: FontWeight.w700,
    ),
  );
}

BoxDecoration _panelCard(LumaPalette luma) => BoxDecoration(
  color: luma.surface,
  borderRadius: BorderRadius.circular(16),
  border: Border.all(color: luma.border.withValues(alpha: 0.6)),
);

class _AccountAvatar extends StatelessWidget {
  const _AccountAvatar({required this.account, this.size = 40});
  final McAccount account;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = McSquareImage(
      size: size,
      radius: 8,
      seed: account.uuid,
      fallbackIcon: Icons.person_rounded,
    );
    final url = account.avatarUrl;
    if (url == null) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        url,
        width: size,
        height: size,
        filterQuality: FilterQuality.none,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}

/// Which account the game starts with, and a menu to change it: a card in
/// the side panel, or just the face in the top bar when [compactColor] is
/// set, which colours the stand-in shown while there is no account.
class AccountSwitcher extends StatefulWidget {
  const AccountSwitcher({
    super.key,
    required this.repository,
    this.compactColor,
  });
  final MinecraftLauncherRepository repository;
  final Color? compactColor;

  @override
  State<AccountSwitcher> createState() => _AccountSwitcherState();
}

class _AccountSwitcherState extends State<AccountSwitcher> {
  late final Stream<List<McAccount>> _accounts = widget.repository
      .watchAccounts();

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final nav = LauncherNav.maybeOf(context);
    final repository = widget.repository;
    final compactColor = widget.compactColor;
    return StreamBuilder<List<McAccount>>(
      stream: _accounts,
      builder: (context, snapshot) {
        final accounts = snapshot.data ?? const <McAccount>[];
        McAccount? active;
        for (final account in accounts) {
          if (account.isActive) active = account;
        }
        if (active == null && compactColor != null) {
          return IconButton(
            tooltip: t.minecraftLauncherTabAccounts,
            onPressed: () => nav?.openSection(LauncherSection.accounts),
            color: compactColor,
            iconSize: 21,
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.person_outline_rounded),
          );
        }
        if (active == null) {
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: _panelCard(luma),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.minecraftLauncherNoAccounts,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  t.mcLauncherAddAccountFirst,
                  style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                ),
                const SizedBox(height: 12),
                McBrandButton(
                  label: t.mcLauncherAddAccount,
                  icon: Icons.person_add_alt_rounded,
                  onTap: () => nav?.openSection(LauncherSection.accounts),
                ),
              ],
            ),
          );
        }
        final current = active;
        final needsSignIn = MinecraftLauncherRepository.requiresSignIn(current);
        final menu = PopupMenuButton<int>(
          tooltip: t.mcLauncherSwitchAccount,
          borderRadius: BorderRadius.circular(compactColor != null ? 8 : 16),
          color: luma.surface,
          position: PopupMenuPosition.under,
          onSelected: (id) {
            if (id < 0) {
              nav?.openSection(LauncherSection.accounts);
            } else {
              repository.setActiveAccount(id);
            }
          },
          itemBuilder: (context) => [
            for (final account in accounts)
              PopupMenuItem(
                value: account.id,
                child: Row(
                  children: [
                    _AccountAvatar(account: account, size: 24),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        account.username,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (account.isActive)
                      Icon(
                        Icons.check_rounded,
                        size: 18,
                        color: launcherBrand(luma).fill,
                      ),
                  ],
                ),
              ),
            const PopupMenuDivider(),
            PopupMenuItem(
              value: -1,
              child: LauncherMenuRow(
                icon: Icons.manage_accounts_outlined,
                label: t.mcLauncherManageAccounts,
              ),
            ),
          ],
          child: compactColor != null
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Badge(
                    isLabelVisible: needsSignIn,
                    backgroundColor: luma.warning,
                    child: _AccountAvatar(account: current, size: 28),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.all(11),
                  child: Row(
                    children: [
                      _AccountAvatar(account: current),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              current.username,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: luma.textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              needsSignIn
                                  ? t.minecraftLauncherSignInAgain
                                  : current.type == 'microsoft'
                                  ? t.minecraftLauncherMicrosoftAccount
                                  : t.minecraftLauncherOfflineAccount,
                              style: TextStyle(
                                color: needsSignIn
                                    ? luma.warning
                                    : luma.textMuted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.expand_more_rounded,
                        color: luma.textSecondary,
                      ),
                    ],
                  ),
                ),
        );
        if (compactColor != null) return menu;
        return Material(
          color: luma.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: luma.border.withValues(alpha: 0.6)),
          ),
          clipBehavior: Clip.antiAlias,
          child: menu,
        );
      },
    );
  }
}

class _RunningRow extends StatelessWidget {
  const _RunningRow({required this.instance});
  final McInstance instance;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
      decoration: _panelCard(luma),
      child: Row(
        children: [
          McInstanceIcon(instance: instance, size: 32, radius: 8),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              instance.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: luma.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            tooltip: t.commonStop,
            onPressed: () => stopInstance(instance.id),
            icon: Icon(Icons.stop_circle_outlined, color: luma.danger),
          ),
        ],
      ),
    );
  }
}

/// Totals over everything played, in luma and as imported from other
/// launchers, opening the Activity page.
class _StatsCard extends StatefulWidget {
  const _StatsCard({required this.instances, required this.repository});
  final List<McInstance> instances;
  final MinecraftLauncherRepository repository;

  @override
  State<_StatsCard> createState() => _StatsCardState();
}

class _StatsCardState extends State<_StatsCard> {
  late final _imported = widget.repository.watchImportedStats();

  @override
  Widget build(BuildContext context) => StreamBuilder<List<McImportedStat>>(
    stream: _imported,
    builder: (context, snapshot) => _card(context, snapshot.data ?? const []),
  );

  Widget _card(BuildContext context, List<McImportedStat> imported) {
    final luma = context.luma;
    final t = L.of(context);
    final instances = widget.instances;
    final elsewhere = imported.fold<int>(0, (sum, i) => sum + i.playTimeSeconds);
    var seconds = elsewhere;
    var most = 0;
    String? favourite;
    for (final (name, played) in [
      for (final i in instances) (i.name, i.totalPlayTimeSeconds),
      for (final i in imported) (i.name, i.playTimeSeconds),
    ]) {
      if (played > most) {
        most = played;
        favourite = name;
      }
    }
    for (final instance in instances) {
      seconds += instance.totalPlayTimeSeconds;
    }
    Widget row(IconData icon, String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 16, color: luma.textMuted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: luma.textSecondary, fontSize: 13),
            ),
          ),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: luma.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: luma.border.withValues(alpha: 0.6)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: seconds == 0
                ? null
                : () => openActivityPage(context, widget.repository),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: Column(
                children: [
                  row(
                    Icons.schedule_rounded,
                    t.mcLauncherPlaytime,
                    playLength(t, Duration(seconds: seconds)),
                  ),
                  if (elsewhere > 0)
                    row(
                      Icons.download_rounded,
                      t.mcStatsOtherLaunchers,
                      playLength(t, Duration(seconds: elsewhere)),
                    ),
                  row(
                    Icons.grid_view_rounded,
                    t.mcLauncherInstancesTitle,
                    '${instances.length}',
                  ),
                  if (favourite != null)
                    row(
                      Icons.favorite_rounded,
                      t.mcLauncherMostPlayed,
                      favourite,
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        LumaGhostButton(
          label: t.mcStatsImport,
          icon: Icons.download_rounded,
          onTap: () => showStatsImportDialog(context, widget.repository),
        ),
      ],
    );
  }
}

/// The last seven days as bars, opening the Activity page. Hidden until
/// there is something to show.
class _WeekCard extends StatefulWidget {
  const _WeekCard({required this.repository});
  final MinecraftLauncherRepository repository;

  @override
  State<_WeekCard> createState() => _WeekCardState();
}

class _WeekCardState extends State<_WeekCard> {
  late final _sessions = widget.repository.watchSessions();

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return StreamBuilder<List<McLaunchHistoryData>>(
      stream: _sessions,
      builder: (context, snapshot) {
        final stats = SessionStats.fromHistory(snapshot.data ?? const []);
        if (stats.sessions.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Material(
            color: luma.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: luma.border.withValues(alpha: 0.6)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => openActivityPage(context, widget.repository),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            t.mcActivityLast7,
                            style: TextStyle(
                              color: luma.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        Text(
                          playLength(t, stats.playedInLastDays(7)),
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: luma.textMuted,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    PlaytimeBars(days: stats.lastDays(7), height: 110),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HostingTeaser extends StatefulWidget {
  const _HostingTeaser();

  @override
  State<_HostingTeaser> createState() => _HostingTeaserState();
}

class _HostingTeaserState extends State<_HostingTeaser> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final brand = launcherBrand(luma);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: () =>
            LauncherNav.maybeOf(context)?.openSection(LauncherSection.servers),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.alphaBlend(
                  brand.fill.withValues(alpha: 0.22),
                  luma.surface,
                ),
                luma.surface,
              ],
            ),
            border: Border.all(
              color: brand.fill.withValues(alpha: _hovering ? 0.6 : 0.25),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.dns_rounded, color: brand.fill, size: 26),
              const SizedBox(height: 10),
              Text(
                t.mcLauncherGetAServer,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                t.mcLauncherServersIntro,
                style: TextStyle(
                  color: luma.textSecondary,
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
