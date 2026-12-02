import 'package:flutter/material.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../l10n/current_l.dart';
import '../../../../theme/luma_theme.dart';
import 'ai_usage_page.dart';
import 'ai_agent_builder_tab.dart';
import 'ai_markdown_library_tab.dart';
import 'assets/assets_tab.dart';
import 'datasets_tab.dart';
import 'leaderboard/ai_leaderboard_tab.dart';
import 'open_source/open_source_tab.dart';
import 'tests/tests_tab.dart';

/// The plugin's sections, in sidebar order.
enum AiUsageSection {
  usage(icon: Icons.query_stats_rounded),
  leaderboard(icon: Icons.leaderboard_rounded),
  openSource(icon: Icons.memory_rounded),
  library(icon: Icons.menu_book_rounded),
  agents(icon: Icons.smart_toy_rounded),
  tests(icon: Icons.science_rounded),
  assets(icon: Icons.inventory_2_rounded),
  datasets(icon: Icons.storage_rounded);

  const AiUsageSection({required this.icon});

  final IconData icon;

  String get label => switch (this) {
    AiUsageSection.usage => currentL.aiUsageSectionUsage,
    AiUsageSection.leaderboard => currentL.aiUsageSectionLeaderboard,
    AiUsageSection.openSource => currentL.aiUsageSectionOpenSource,
    AiUsageSection.library => currentL.aiUsageSectionLibrary,
    AiUsageSection.agents => currentL.aiUsageSectionAgents,
    AiUsageSection.tests => currentL.aiUsageSectionTests,
    AiUsageSection.assets => currentL.aiUsageSectionAssets,
    AiUsageSection.datasets => currentL.aiUsageSectionDatasets,
  };

  /// One-line description, shown under the label while the rail is expanded
  /// and as the tooltip while it is collapsed.
  String get blurb => switch (this) {
    AiUsageSection.usage => currentL.aiUsageSectionUsageBlurb,
    AiUsageSection.leaderboard => currentL.aiUsageSectionLeaderboardBlurb,
    AiUsageSection.openSource => currentL.aiUsageSectionOpenSourceBlurb,
    AiUsageSection.library => currentL.aiUsageSectionLibraryBlurb,
    AiUsageSection.agents => currentL.aiUsageSectionAgentsBlurb,
    AiUsageSection.tests => currentL.aiUsageSectionTestsBlurb,
    AiUsageSection.assets => currentL.aiUsageSectionAssetsBlurb,
    AiUsageSection.datasets => currentL.aiUsageSectionDatasetsBlurb,
  };
}

/// The AI Tools and Data plugin's frame: a collapsible sidebar on the left and the
/// selected section on the right.
///
/// The sections are kept alive in an [IndexedStack] rather than rebuilt on
/// every switch — the usage dashboard holds a scan in flight and a range
/// selection, and the leaderboard holds a scroll position and filters, none
/// of which should reset because the user glanced at another tab.
///
/// The sections sit on a navigator of their own, so the pages they open (a
/// test, its arena, a model's details) stay beside the sidebar and under
/// luma's top bar instead of covering the window. Picking a section in the
/// sidebar closes whatever was open on top.
class AiUsagePage extends StatefulWidget {
  const AiUsagePage({super.key, this.navigatorKey});

  /// How luma's shell reaches that navigator for the system Back button.
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  State<AiUsagePage> createState() => _AiUsagePageState();
}

class _AiUsagePageState extends State<AiUsagePage> {
  AiUsageSection _section = AiUsageSection.usage;
  bool _collapsed = false;

  late final GlobalKey<NavigatorState> _navigatorKey =
      widget.navigatorKey ?? GlobalKey<NavigatorState>();

  /// Bumped on every section change. The navigator builds its first route
  /// once, so that route listens to this to show the new section.
  final ValueNotifier<int> _revision = ValueNotifier(0);

  /// Bumped every time the Tests section is selected. It keys [TestsTab], so
  /// the tab is rebuilt from scratch on each visit and re-rolls the random
  /// artwork on its hero tiles — an IndexedStack otherwise keeps the state
  /// (and the first picture drawn) alive for the life of the page.
  int _testsVisit = 0;

  @override
  void dispose() {
    _revision.dispose();
    super.dispose();
  }

  void _select(AiUsageSection section) {
    _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    setState(() {
      if (section == AiUsageSection.tests && section != _section) {
        _testsVisit++;
      }
      _section = section;
    });
    _revision.value++;
  }

  Widget _sectionStack() => IndexedStack(
    index: _section.index,
    children: [
      const AiUsageDashboardTab(),
      const AiLeaderboardTab(),
      const OpenSourceTab(),
      const AiMarkdownLibraryTab(),
      const AiAgentBuilderTab(),
      TestsTab(key: ValueKey(_testsVisit)),
      const AssetsTab(),
      const DatasetsTab(),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final sections = Navigator(
      key: _navigatorKey,
      onGenerateRoute: (_) => MaterialPageRoute<void>(
        builder: (_) => ValueListenableBuilder<int>(
          valueListenable: _revision,
          builder: (_, _, _) => _sectionStack(),
        ),
      ),
    );
    if (context.isPhoneWidth) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: LumaSegmentedTabs(
              tabs: [
                for (final section in AiUsageSection.values) section.label,
              ],
              selectedIndex: _section.index,
              scrollable: true,
              onSelect: (index) => _select(AiUsageSection.values[index]),
            ),
          ),
          Expanded(child: sections),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionRail(
          selected: _section,
          collapsed: _collapsed,
          onSelect: _select,
          onToggleCollapsed: () => setState(() => _collapsed = !_collapsed),
        ),
        Container(width: 1, color: luma.border),
        Expanded(child: sections),
      ],
    );
  }
}

/// The collapsible rail. Expanded it shows an icon, a label and a blurb;
/// collapsed it is icons only, each with a tooltip so the destination is
/// still nameable — an icon with no accessible name is not a navigation item.
class _SectionRail extends StatelessWidget {
  const _SectionRail({
    required this.selected,
    required this.collapsed,
    required this.onSelect,
    required this.onToggleCollapsed,
  });

  final AiUsageSection selected;
  final bool collapsed;
  final ValueChanged<AiUsageSection> onSelect;
  final VoidCallback onToggleCollapsed;

  static const double _expandedWidth = 208;
  static const double _collapsedWidth = 64;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: collapsed ? _collapsedWidth : _expandedWidth,
      color: luma.rail,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              primary: false,
              padding: const EdgeInsets.only(top: 12),
              children: [
                for (final section in AiUsageSection.values)
                  _RailItem(
                    section: section,
                    selected: section == selected,
                    collapsed: collapsed,
                    onTap: () => onSelect(section),
                  ),
              ],
            ),
          ),
          _CollapseButton(collapsed: collapsed, onTap: onToggleCollapsed),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.section,
    required this.selected,
    required this.collapsed,
    required this.onTap,
  });

  final AiUsageSection section;
  final bool selected;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final foreground = selected ? luma.textPrimary : luma.textSecondary;

    final row = Row(
      children: [
        // The selected marker is a bar, not just a tint: colour alone should
        // never be the only thing distinguishing the current destination.
        AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 3,
          height: 26,
          decoration: BoxDecoration(
            color: selected ? luma.accent : Colors.transparent,
            borderRadius: const BorderRadius.horizontal(
              right: Radius.circular(3),
            ),
          ),
        ),
        SizedBox(width: collapsed ? 17 : 13),
        Icon(
          section.icon,
          size: 20,
          color: selected ? luma.accent : foreground,
        ),
        if (!collapsed) ...[
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  section.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
                Text(
                  section.blurb,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: luma.textMuted, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
        ],
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Material(
        color: selected ? luma.accentSubtle : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: luma.surfaceHover,
          child: Tooltip(
            message: collapsed
                ? t.aiUsageSectionTooltip(section.label, section.blurb)
                : '',
            waitDuration: const Duration(milliseconds: 400),
            child: Semantics(
              label: section.label,
              selected: selected,
              button: true,
              child: SizedBox(height: 48, child: row),
            ),
          ),
        ),
      ),
    );
  }
}

class _CollapseButton extends StatelessWidget {
  const _CollapseButton({required this.collapsed, required this.onTap});

  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final label = collapsed ? t.aiUsageSidebarExpand : t.aiUsageSidebarCollapse;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: luma.surfaceHover,
          child: Tooltip(
            message: label,
            child: Semantics(
              label: label,
              button: true,
              child: SizedBox(
                height: 44,
                child: Row(
                  children: [
                    SizedBox(width: collapsed ? 20 : 16),
                    Icon(
                      collapsed
                          ? Icons.keyboard_double_arrow_right_rounded
                          : Icons.keyboard_double_arrow_left_rounded,
                      size: 18,
                      color: luma.textMuted,
                    ),
                    if (!collapsed) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          t.aiUsageSidebarCollapseShort,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: luma.textMuted, fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
