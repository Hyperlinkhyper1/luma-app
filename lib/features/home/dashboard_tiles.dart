import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/nav_rail.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/luma_theme.dart';
import '../../finance/finance_scope.dart';
import '../../finance/logic/finance_logic.dart';
import '../../settings/ai_features.dart';
import '../../settings/settings_scope.dart';
import '../notes/notes_repository.dart';
import '../plugins/plugin_l10n.dart';
import '../plugins/plugin_scope.dart';
import '../plugins/installed/calculator/calc_expression.dart';
import '../plugins/installed/errands/errands_scope.dart';
import '../plugins/installed/errands/errands_repository.dart';
import '../plugins/installed/minecraft_launcher/minecraft_launcher_scope.dart';
import '../plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import '../plugins/installed/minecraft_launcher/logic/active_launch_registry.dart';
import '../plugins/installed/minecraft_launcher/ui/download_progress_sheet.dart';
import '../plugins/installed/steam_tools/cs2_market_scope.dart';
import '../plugins/installed/steam_tools/steam_scope.dart';
import 'home_layout.dart';
import 'dashboard_connected_tiles.dart';
import 'dashboard_extra_tiles.dart';
import 'dashboard_steam_tiles.dart';
import 'home_classic_tiles.dart';

String? _configString(Map<String, dynamic> config, String key) =>
    config[key] is String ? config[key] as String : null;

const _shortcutDestinations = {1, 2, 3, 4, 6, 7};

/// Whether [tile] is an AI feature: the AI Usage tile, a shortcut to the
/// Assistant (an unknown destination falls back to it), or a plugin tile
/// for an AI plugin. Hidden from Home while "No AI" is on.
bool isAiDashboardTile(HomeTile tile) => switch (tile.kind) {
  'ai_usage' => true,
  'shortcut' => !_shortcutDestinations.contains(tile.config['destination']),
  'plugin' => isAiPlugin(_configString(tile.config, 'pluginId') ?? ''),
  _ => false,
};

int _configMinutes(Map<String, dynamic> config) {
  final value = config['minutes'];
  return value is num && value.isFinite ? value.clamp(1, 1440).toInt() : 25;
}

/// What a tile is for, which is how the Add tile picker groups them.
enum DashboardTileCategory { money, everyday, shortcuts, games, developer }

/// The accent a tile kind wears on the grid and in the Add tile picker.
Color dashboardTileColor(LumaPalette palette, String kind) => switch (kind) {
  'income' ||
  'stocks' ||
  'github_graph' ||
  'minecraft' ||
  'cash_flow' => palette.success,
  'spending' || 'top_spending' || 'upcoming_bills' => palette.danger,
  'note' ||
  'timer' ||
  'sticky' ||
  'recent_notes' ||
  'countdown' => palette.warning,
  'errands' ||
  'clock' ||
  'calendar' ||
  'stopwatch' ||
  'time_progress' => Color.lerp(palette.accent, palette.success, .65)!,
  _ => palette.accent,
};

class DashboardTileDefinition {
  const DashboardTileDefinition(
    this.kind,
    this.icon,
    this.defaultWidth,
    this.defaultHeight, {
    required this.category,
  });
  final String kind;
  final IconData icon;
  final int defaultWidth;
  final int defaultHeight;
  final DashboardTileCategory category;

  String localizedDescription(BuildContext context) {
    final t = L.of(context);
    return switch (kind) {
      'income' => t.homeTileDescIncome,
      'spending' => t.homeTileDescSpending,
      'pots' => t.homeTileDescPots,
      'investments' => t.homeTileDescInvestments,
      'shortcut' => t.homeTileDescShortcut,
      'recent_activity' => t.homeTileDescRecentActivity,
      'finance' => t.homeTileDescFinance,
      'note' => t.homeTileDescNote,
      'plugin' => t.homeTileDescPlugin,
      'minecraft' => t.homeTileDescMinecraft,
      'errands' => t.homeTileDescErrands,
      'stocks' => t.homeTileDescStocks,
      'steam_game_price' => t.homeTileDescSteamGame,
      'cs2_skin_price' => t.homeTileDescCs2Skin,
      'cs2_tracked_graph' => t.homeTileDescCs2Graph,
      'github_graph' => t.homeTileDescGithubGraph,
      'github_issues' => t.homeTileDescGithubIssues,
      'ai_usage' => t.homeTileDescAiUsage,
      'calculator' => t.homeTileDescCalculator,
      'clock' => t.homeTileDescClock,
      'timer' => t.homeTileDescTimer,
      'quick_links' => t.homeTileDescQuickLinks,
      'calendar' => t.homeTileDescCalendar,
      'countdown' => t.homeTileDescCountdown,
      'sticky' => t.homeTileDescSticky,
      'time_progress' => t.homeTileDescTimeProgress,
      'stopwatch' => t.homeTileDescStopwatch,
      'recent_notes' => t.homeTileDescRecentNotes,
      'pot_goals' => t.homeTileDescPotGoals,
      'top_spending' => t.homeTileDescTopSpending,
      'upcoming_bills' => t.homeTileDescUpcomingBills,
      'cash_flow' => t.homeTileDescCashFlow,
      _ => '',
    };
  }

  String localizedTitle(BuildContext context) {
    final t = L.of(context);
    return switch (kind) {
      'income' => t.homeIncomeMonth,
      'spending' => t.homeSpentMonth,
      'pots' => t.homeInPots,
      'investments' => t.homeInvestments,
      'shortcut' => t.homeTileShortcut,
      'recent_activity' => t.homeTileRecentActivity,
      'finance' => t.homeTileFinanceOverview,
      'note' => t.homeTilePinnedNote,
      'plugin' => t.homeTilePluginShortcut,
      'minecraft' => t.homeTileMinecraftInstance,
      'errands' => t.homeTileErrands,
      'stocks' => t.homeTileStockChart,
      'steam_game_price' => t.homeTileSteamGamePrice,
      'cs2_skin_price' => t.homeTileCs2SkinPrice,
      'cs2_tracked_graph' => t.homeTileCs2TrackedGraph,
      'github_graph' => t.homeTileGithubActivity,
      'github_issues' => t.homeTileGithubIssues,
      'ai_usage' => t.homeTileAiUsage,
      'calculator' => t.homeTileCalculator,
      'clock' => t.homeTileClockDate,
      'timer' => t.homeTileFocusTimer,
      'quick_links' => t.homeTileQuickActions,
      'calendar' => t.homeTileCalendar,
      'countdown' => t.homeTileCountdown,
      'sticky' => t.homeTileSticky,
      'time_progress' => t.homeTileTimeProgress,
      'stopwatch' => t.homeTileStopwatch,
      'recent_notes' => t.homeTileRecentNotes,
      'pot_goals' => t.homeTilePotGoals,
      'top_spending' => t.homeTileTopSpending,
      'upcoming_bills' => t.homeTileUpcomingBills,
      'cash_flow' => t.homeTileCashFlow,
      _ => kind,
    };
  }
}

const _money = DashboardTileCategory.money;
const _everyday = DashboardTileCategory.everyday;
const _shortcuts = DashboardTileCategory.shortcuts;
const _games = DashboardTileCategory.games;
const _developer = DashboardTileCategory.developer;

const dashboardTileDefinitions = [
  DashboardTileDefinition(
    'income',
    Icons.south_west_rounded,
    6,
    2,
    category: _money,
  ),
  DashboardTileDefinition(
    'spending',
    Icons.north_east_rounded,
    6,
    2,
    category: _money,
  ),
  DashboardTileDefinition(
    'pots',
    Icons.savings_rounded,
    6,
    2,
    category: _money,
  ),
  DashboardTileDefinition(
    'investments',
    Icons.trending_up_rounded,
    6,
    2,
    category: _money,
  ),
  DashboardTileDefinition(
    'finance',
    Icons.account_balance_wallet_outlined,
    6,
    5,
    category: _money,
  ),
  DashboardTileDefinition(
    'cash_flow',
    Icons.bar_chart_rounded,
    6,
    5,
    category: _money,
  ),
  DashboardTileDefinition(
    'top_spending',
    Icons.donut_small_outlined,
    4,
    5,
    category: _money,
  ),
  DashboardTileDefinition(
    'pot_goals',
    Icons.flag_outlined,
    4,
    5,
    category: _money,
  ),
  DashboardTileDefinition(
    'upcoming_bills',
    Icons.event_repeat_rounded,
    4,
    5,
    category: _money,
  ),
  DashboardTileDefinition(
    'recent_activity',
    Icons.history_rounded,
    12,
    5,
    category: _money,
  ),
  DashboardTileDefinition(
    'stocks',
    Icons.show_chart_rounded,
    6,
    5,
    category: _money,
  ),
  DashboardTileDefinition(
    'note',
    Icons.sticky_note_2_outlined,
    6,
    5,
    category: _everyday,
  ),
  DashboardTileDefinition(
    'sticky',
    Icons.edit_note_rounded,
    4,
    4,
    category: _everyday,
  ),
  DashboardTileDefinition(
    'recent_notes',
    Icons.description_outlined,
    4,
    5,
    category: _everyday,
  ),
  DashboardTileDefinition(
    'errands',
    Icons.checklist_rounded,
    4,
    5,
    category: _everyday,
  ),
  DashboardTileDefinition(
    'calendar',
    Icons.calendar_month_outlined,
    4,
    6,
    category: _everyday,
  ),
  DashboardTileDefinition(
    'clock',
    Icons.schedule_rounded,
    4,
    3,
    category: _everyday,
  ),
  DashboardTileDefinition(
    'countdown',
    Icons.hourglass_bottom_rounded,
    4,
    3,
    category: _everyday,
  ),
  DashboardTileDefinition(
    'time_progress',
    Icons.data_usage_rounded,
    4,
    5,
    category: _everyday,
  ),
  DashboardTileDefinition(
    'timer',
    Icons.timer_outlined,
    4,
    5,
    category: _everyday,
  ),
  DashboardTileDefinition(
    'stopwatch',
    Icons.av_timer_rounded,
    4,
    5,
    category: _everyday,
  ),
  DashboardTileDefinition(
    'calculator',
    Icons.calculate_outlined,
    4,
    5,
    category: _everyday,
  ),
  DashboardTileDefinition(
    'shortcut',
    Icons.arrow_outward_rounded,
    3,
    3,
    category: _shortcuts,
  ),
  DashboardTileDefinition(
    'plugin',
    Icons.extension_outlined,
    3,
    3,
    category: _shortcuts,
  ),
  DashboardTileDefinition(
    'quick_links',
    Icons.bolt_rounded,
    4,
    4,
    category: _shortcuts,
  ),
  DashboardTileDefinition(
    'minecraft',
    Icons.sports_esports_outlined,
    4,
    4,
    category: _games,
  ),
  DashboardTileDefinition(
    'steam_game_price',
    Icons.sports_esports_outlined,
    6,
    5,
    category: _games,
  ),
  DashboardTileDefinition(
    'cs2_skin_price',
    Icons.sell_outlined,
    6,
    5,
    category: _games,
  ),
  DashboardTileDefinition(
    'cs2_tracked_graph',
    Icons.show_chart_rounded,
    6,
    7,
    category: _games,
  ),
  DashboardTileDefinition(
    'github_graph',
    Icons.grid_on_rounded,
    6,
    4,
    category: _developer,
  ),
  DashboardTileDefinition(
    'github_issues',
    Icons.adjust_rounded,
    6,
    5,
    category: _developer,
  ),
  DashboardTileDefinition(
    'ai_usage',
    Icons.auto_awesome_outlined,
    4,
    4,
    category: _developer,
  ),
];

Future<HomeTile?> configureDashboardTile(
  BuildContext context,
  HomeTile tile,
) async {
  final config = Map<String, dynamic>.from(tile.config);
  final t = L.of(context);
  if (tile.kind == 'shortcut') {
    final destination = await _pick(context, t.homeChooseShortcut, {
      if (aiFeaturesEnabled(context)) '5': t.homeAskAssistant,
      '2': t.navFinance,
      '1': t.navFileConverter,
      '4': t.navNotes,
      '3': t.homeShortcutPasswords,
      '6': t.navPlugins,
      '7': t.navSettings,
    }, '');
    if (destination == null) return null;
    config['destination'] = int.parse(destination);
  } else if (tile.kind == 'note') {
    final notes = NotesRepository.instance.notes;
    final id = await _pick(context, t.homeChooseNote, {
      for (final n in notes)
        n.id: n.title.isEmpty ? t.homeUntitledNote : n.title,
    }, t.homeCreateNoteFirst);
    if (id == null) return null;
    config['noteId'] = id;
  } else if (tile.kind == 'plugin') {
    final installed = await PluginScope.of(context).watchInstalled().first;
    if (!context.mounted) return null;
    final plugins = visiblePlugins(context, installed);
    final id = await _pick(context, t.homeChoosePlugin, {
      for (final p in plugins)
        p.pluginId: pluginDisplayName(t, p.pluginId, p.name),
    }, t.homeInstallPluginFirst);
    if (id == null) return null;
    config['pluginId'] = id;
  } else if (tile.kind == 'minecraft') {
    final instances = await MinecraftLauncherScope.of(
      context,
    ).watchInstances().first;
    if (!context.mounted) return null;
    final id = await _pick(context, t.homeChooseInstance, {
      for (final i in instances) i.id: '${i.name} · ${i.versionId}',
    }, t.homeCreateInstanceFirst);
    if (id == null) return null;
    config['instanceId'] = id;
    final instance = instances.firstWhere((instance) => instance.id == id);
    config['instanceName'] = instance.name;
    config['instanceVersion'] = instance.versionId;
    config['instanceLoader'] = instance.loader;
  } else if (tile.kind == 'steam_game_price') {
    try {
      final games = await SteamScope.of(context).watchTrackedGames().first;
      if (!context.mounted) return null;
      final id = await _pick(context, t.homeChooseSteamGame, {
        if (games.isNotEmpty) '__all__': t.homeSteamAllGames,
        for (final game in games) '${game.appId}': game.name,
      }, t.homeSteamGamesEmpty);
      if (id == null) return null;
      if (id == '__all__') {
        config.remove('appId');
      } else {
        config['appId'] = int.parse(id);
      }
    } catch (_) {
      if (context.mounted) {
        await _pick(context, t.homeChooseSteamGame, {}, t.homeSteamDataError);
      }
      return null;
    }
  } else if (tile.kind == 'cs2_skin_price' ||
      tile.kind == 'cs2_tracked_graph') {
    try {
      final repository = Cs2MarketScope.of(context);
      final entries = await repository.watchAllEntries().first;
      final items = await repository.watchTrackedItems().first;
      if (!context.mounted) return null;
      final tracked = entries.map((entry) => entry.marketHashName).toSet();
      final skins = items.where(
        (item) => tracked.contains(item.marketHashName),
      );
      final hash = await _pick(context, t.homeChooseCs2Skin, {
        if (skins.isNotEmpty) '__all__': t.homeSteamAllSkins,
        for (final item in skins) item.marketHashName: item.marketHashName,
      }, t.homeSteamSkinsEmpty);
      if (hash == null) return null;
      if (hash == '__all__') {
        config.remove('marketHashName');
      } else {
        config['marketHashName'] = hash;
      }
    } catch (_) {
      if (context.mounted) {
        await _pick(context, t.homeChooseCs2Skin, {}, t.homeSteamDataError);
      }
      return null;
    }
  } else if (tile.kind == 'countdown') {
    final current = DateTime.tryParse(_configString(config, 'date') ?? '');
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      helpText: t.homeCountdownPickDate,
      initialDate: current ?? DateTime(now.year, now.month, now.day + 30),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (date == null || !context.mounted) return null;
    final label = await _input(
      context,
      t.homeCountdownLabelInput,
      _configString(config, 'label') ?? '',
    );
    if (label == null) return null;
    config['date'] =
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    config['label'] = label.trim();
  } else if (tile.kind == 'sticky') {
    final text = await _input(
      context,
      t.homeStickyInput,
      _configString(config, 'text') ?? '',
      multiline: true,
    );
    if (text == null) return null;
    config['text'] = text.trim();
  } else if (tile.kind == 'stocks' ||
      tile.kind == 'github_issues' ||
      tile.kind == 'timer') {
    final key = tile.kind == 'stocks'
        ? 'symbol'
        : tile.kind == 'timer'
        ? 'minutes'
        : 'repository';
    final label = tile.kind == 'stocks'
        ? t.homeStockSymbolInput
        : tile.kind == 'timer'
        ? t.homeTimerMinutesInput
        : t.homeRepositoryInput;
    final value = await _input(
      context,
      label,
      '${config[key] ?? (key == 'minutes' ? 25 : '')}',
      numeric: key == 'minutes',
    );
    if (value == null) return null;
    config[key] = key == 'minutes'
        ? (int.tryParse(value) ?? 25).clamp(1, 1440)
        : value.trim();
  }
  return tile.copyWith(config: config);
}

Future<String?> _pick(
  BuildContext context,
  String title,
  Map<String, String> options,
  String empty,
) => showDialog<String>(
  context: context,
  builder: (context) => SimpleDialog(
    title: Text(title),
    children: options.isEmpty
        ? [Padding(padding: const EdgeInsets.all(24), child: Text(empty))]
        : options.entries
              .map(
                (e) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, e.key),
                  child: Text(e.value),
                ),
              )
              .toList(),
  ),
);

Future<String?> _input(
  BuildContext context,
  String label,
  String initial, {
  bool numeric = false,
  bool multiline = false,
}) async {
  var input = initial;
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(label),
      content: TextFormField(
        initialValue: initial,
        onChanged: (value) => input = value,
        autofocus: true,
        minLines: multiline ? 4 : 1,
        maxLines: multiline ? 8 : 1,
        keyboardType: numeric
            ? TextInputType.number
            : multiline
            ? TextInputType.multiline
            : TextInputType.text,
        inputFormatters: numeric
            ? [FilteringTextInputFormatter.digitsOnly]
            : null,
        onFieldSubmitted: multiline
            ? null
            : (value) => Navigator.pop(context, value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(L.of(context).commonCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, input),
          child: Text(L.of(context).commonSave),
        ),
      ],
    ),
  );

  return result;
}

class DashboardTileContent extends StatelessWidget {
  const DashboardTileContent({
    super.key,
    required this.tile,
    required this.onNavigate,
    required this.onPlugin,
    this.editing = false,
  });
  final HomeTile tile;
  final ValueChanged<int> onNavigate;
  final ValueChanged<String> onPlugin;

  /// Tiles that draw their own badge and label hand it back to the grid's
  /// header while the layout is being edited.
  final bool editing;
  @override
  Widget build(BuildContext context) {
    final child = switch (tile.kind) {
      'income' ||
      'spending' ||
      'pots' ||
      'investments' => HomeClassicMetric(kind: tile.kind, editing: editing),
      'recent_activity' => const HomeRecentActivity(),
      'shortcut' => HomeClassicShortcut(
        destination: tile.config['destination'] is int
            ? tile.config['destination'] as int
            : 5,
        onNavigate: onNavigate,
        editing: editing,
      ),
      'finance' => const _FinanceTile(),
      'note' => _NoteTile(id: _configString(tile.config, 'noteId')),
      'plugin' => _PluginTile(
        id: _configString(tile.config, 'pluginId'),
        onPlugin: onPlugin,
      ),
      'minecraft' => _MinecraftTile(
        id: _configString(tile.config, 'instanceId'),
        name: _configString(tile.config, 'instanceName'),
        version: _configString(tile.config, 'instanceVersion'),
        loader: _configString(tile.config, 'instanceLoader'),
      ),
      'errands' => const _ErrandsTile(),
      'stocks' => DashboardStocksTile(
        symbol: _configString(tile.config, 'symbol'),
      ),
      'steam_game_price' => DashboardSteamGamePriceTile(
        appId: tile.config['appId'] is int ? tile.config['appId'] as int : null,
        onOpen: () => onPlugin('game-tools'),
      ),
      'cs2_skin_price' => DashboardCs2SkinPriceTile(
        marketHashName: _configString(tile.config, 'marketHashName'),
        onOpen: () => onPlugin('game-tools'),
      ),
      'cs2_tracked_graph' => DashboardCs2TrackedGraphTile(
        marketHashName: _configString(tile.config, 'marketHashName'),
        onOpen: () => onPlugin('game-tools'),
      ),
      'github_graph' => const DashboardGithubTile(issues: false),
      'github_issues' => DashboardGithubTile(
        issues: true,
        repository: _configString(tile.config, 'repository'),
      ),
      'ai_usage' => const DashboardAiUsageTile(),
      'calculator' => const _CalculatorTile(),
      'clock' => const _ClockTile(),
      'timer' => _TimerTile(id: tile.id, minutes: _configMinutes(tile.config)),
      'calendar' => const DashboardCalendarTile(),
      'countdown' => DashboardCountdownTile(
        date: DateTime.tryParse(_configString(tile.config, 'date') ?? ''),
        label: _configString(tile.config, 'label'),
      ),
      'sticky' => DashboardStickyTile(text: _configString(tile.config, 'text')),
      'time_progress' => const DashboardTimeProgressTile(),
      'stopwatch' => DashboardStopwatchTile(id: tile.id),
      'recent_notes' => DashboardRecentNotesTile(onOpen: () => onNavigate(4)),
      'pot_goals' => const DashboardPotGoalsTile(),
      'top_spending' => const DashboardTopSpendingTile(),
      'upcoming_bills' => const DashboardUpcomingBillsTile(),
      'cash_flow' => const DashboardCashFlowTile(),
      'quick_links' => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final entry in {
            1: L.of(context).homeQuickConvertFiles,
            2: L.of(context).homeQuickFinances,
            3: L.of(context).homeShortcutPasswords,
            if (aiFeaturesEnabled(context)) 5: L.of(context).navAssistant,
            NavRail.settingsIndex: L.of(context).navSettings,
          }.entries)
            ActionChip(
              label: Text(entry.value),
              onPressed: () => onNavigate(entry.key),
            ),
        ],
      ),
      _ => Text(L.of(context).homeTileUnavailable),
    };
    final pluginId = switch (tile.kind) {
      'minecraft' => 'minecraft-launcher',
      'errands' => 'errand-manager',
      'calculator' => 'calculator',
      'github_graph' || 'github_issues' => 'account-overview',
      'ai_usage' => 'ai-usage',
      'steam_game_price' ||
      'cs2_skin_price' ||
      'cs2_tracked_graph' => 'game-tools',
      _ => null,
    };
    if (pluginId == null) return child;
    return StreamBuilder(
      stream: PluginScope.of(context).watchInstalled(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text(L.of(context).homeCouldNotLoadPlugins);
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!snapshot.data!.any((p) => p.pluginId == pluginId)) {
          final t = L.of(context);
          return Text(
            t.homeInstallPluginToUse(
              pluginDisplayName(t, pluginId, pluginId.replaceAll('_', ' ')),
            ),
          );
        }
        return child;
      },
    );
  }
}

class _NoteTile extends StatelessWidget {
  const _NoteTile({this.id});
  final String? id;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: NotesRepository.instance,
    builder: (context, _) {
      final matches = NotesRepository.instance.notes.where((n) => n.id == id);
      if (matches.isEmpty) {
        return Text(L.of(context).homeNoteTileEmpty);
      }
      final note = matches.first;
      final lines = note.content.split('\n');
      return ListView(
        padding: EdgeInsets.zero,
        children: [
          Text(
            note.title.isEmpty ? L.of(context).homeUntitledNote : note.title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < lines.length; i++) _noteLine(note, lines, i),
        ],
      );
    },
  );
  Widget _noteLine(Note note, List<String> lines, int index) {
    final match = RegExp(r'^(?:- )?\[( |x|X)\] (.*)$').firstMatch(lines[index]);
    if (match == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Text(lines[index]),
      );
    }
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(match.group(2)!),
      value: match.group(1) != ' ',
      onChanged: (checked) {
        final latest = NotesRepository.instance.notes
            .where((n) => n.id == note.id)
            .firstOrNull;
        if (latest == null || latest.content != note.content) return;
        lines[index] =
            '${lines[index].startsWith('- ') ? '- ' : ''}[${checked == true ? 'x' : ' '}] ${match.group(2)}';
        NotesRepository.instance.update(note.id, content: lines.join('\n'));
      },
    );
  }
}

class _PluginTile extends StatelessWidget {
  const _PluginTile({this.id, required this.onPlugin});
  final String? id;
  final ValueChanged<String> onPlugin;
  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: PluginScope.of(context).watchInstalled(),
    builder: (context, snapshot) {
      final plugin = snapshot.data?.where((p) => p.pluginId == id).firstOrNull;
      if (plugin == null) {
        return Text(L.of(context).homeChoosePluginInSettings);
      }
      return Center(
        child: FilledButton.tonalIcon(
          onPressed: () => onPlugin(plugin.pluginId),
          icon: const Icon(Icons.arrow_outward_rounded),
          label: Text(
            pluginDisplayName(L.of(context), plugin.pluginId, plugin.name),
          ),
        ),
      );
    },
  );
}

class _ErrandsTile extends StatelessWidget {
  const _ErrandsTile();
  @override
  Widget build(BuildContext context) {
    final repo = ErrandsScope.of(context);
    return StreamBuilder<List<ErrandRecord>>(
      stream: repo.watchErrands(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text(L.of(context).homeCouldNotLoadErrands);
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final errands = snapshot.data!;
        if (errands.isEmpty) {
          return Text(L.of(context).homeErrandsEmpty);
        }
        return ListView(
          padding: EdgeInsets.zero,
          children: [
            for (final e in errands)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                value: e.wasDoneOn(DateTime.now()),
                title: Text(e.name),
                subtitle: Text(
                  e.isDueOn(DateTime.now())
                      ? L.of(context).homeErrandDueToday
                      : '${e.nextDue.day}/${e.nextDue.month} · ${e.repeatLabel}',
                ),
                onChanged: (done) async {
                  try {
                    if (done == true) {
                      await repo.complete(e);
                    } else {
                      await repo.uncomplete(e);
                    }
                  } catch (error) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            L.of(context).homeErrandUpdateFailed('$error'),
                          ),
                        ),
                      );
                    }
                  }
                },
              ),
          ],
        );
      },
    );
  }
}

class _MinecraftTile extends StatefulWidget {
  const _MinecraftTile({this.id, this.name, this.version, this.loader});
  final String? id;
  final String? name, version, loader;
  @override
  State<_MinecraftTile> createState() => _MinecraftTileState();
}

class _MinecraftTileState extends State<_MinecraftTile> {
  bool _busy = false;
  Future<void> _play(McInstance instance) async {
    final repo = MinecraftLauncherScope.of(context);
    setState(() => _busy = true);
    int? launchId;
    try {
      final account = await repo.watchActiveAccount().first;
      if (!mounted) return;
      if (account == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(L.of(context).homeMinecraftAddAccount)),
        );
        return;
      }
      launchId = await repo.recordLaunchStart(instance.id);
      if (!mounted) {
        await repo.recordLaunchEnd(launchId, exitCode: -1);
        return;
      }
      final handle = await showDownloadProgressAndLaunch(
        context,
        instance: instance,
        account: account,
      );
      if (handle == null) {
        await repo.recordLaunchEnd(launchId, exitCode: -1);
        return;
      }
      ActiveLaunchRegistry.instance.register(instance.id, handle);
      await repo.markLaunched(instance.id);
      final completedLaunchId = launchId;
      unawaited(
        handle.exitCode.then(
          (code) => repo.recordLaunchEnd(
            completedLaunchId,
            exitCode: code,
            logFilePath: handle.logFilePath,
          ),
        ),
      );
    } catch (error) {
      if (launchId != null) await repo.recordLaunchEnd(launchId, exitCode: -1);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(L.of(context).homeLaunchFailed('$error'))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: MinecraftLauncherScope.of(context).watchInstances(),
    builder: (context, snapshot) {
      var instance = snapshot.data?.where((i) => i.id == widget.id).firstOrNull;
      if (instance == null &&
          widget.name != null &&
          widget.version != null &&
          widget.loader != null) {
        final matches = snapshot.data
            ?.where(
              (i) =>
                  i.name == widget.name &&
                  i.versionId == widget.version &&
                  i.loader == widget.loader,
            )
            .toList();
        if (matches?.length == 1) instance = matches!.single;
      }
      final selected = instance;
      if (selected == null) {
        return Text(L.of(context).homeChooseInstanceInSettings);
      }
      return ListenableBuilder(
        listenable: ActiveLaunchRegistry.instance,
        builder: (context, _) {
          final running = ActiveLaunchRegistry.instance.isRunning(selected.id);
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  selected.name,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                Text('${selected.versionId} · ${selected.loader}'),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _busy || running ? null : () => _play(selected),
                  icon: Icon(
                    running ? Icons.sports_esports : Icons.play_arrow_rounded,
                  ),
                  label: Text(
                    _busy
                        ? L.of(context).homeMinecraftPreparing
                        : running
                        ? L.of(context).homeMinecraftRunning
                        : L.of(context).homeMinecraftPlayNow,
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

class _CalculatorTile extends StatefulWidget {
  const _CalculatorTile();
  @override
  State<_CalculatorTile> createState() => _CalculatorTileState();
}

class _CalculatorTileState extends State<_CalculatorTile> {
  final _input = TextEditingController();
  String _result = '0';
  double _answer = 0;
  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _calculate() {
    setState(() {
      try {
        _answer = CalcExpression.evaluateOnce(_input.text, ans: _answer);
        _result = formatCalcNumber(_answer);
      } catch (error) {
        _result = '$error';
      }
    });
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _input,
          decoration: InputDecoration(
            hintText: L.of(context).homeCalcHint,
            isDense: true,
          ),
          onSubmitted: (_) => _calculate(),
        ),
        const SizedBox(height: 12),
        SelectableText(
          _result,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: -.6,
            color: context.luma.accent,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (final key in [
              '7',
              '8',
              '9',
              '/',
              '4',
              '5',
              '6',
              '*',
              '1',
              '2',
              '3',
              '-',
              '0',
              '.',
              '(',
              ')',
              '+',
              'ans',
            ])
              SizedBox(
                width: 42,
                height: 34,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: () {
                    final selection = _input.selection;
                    final start = selection.isValid
                        ? selection.start
                        : _input.text.length;
                    final end = selection.isValid ? selection.end : start;
                    _input.value = TextEditingValue(
                      text: _input.text.replaceRange(start, end, key),
                      selection: TextSelection.collapsed(
                        offset: start + key.length,
                      ),
                    );
                  },
                  child: Text(key),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            TextButton(
              onPressed: () {
                _input.clear();
                setState(() => _result = '0');
              },
              child: Text(L.of(context).commonClear),
            ),
            const Spacer(),
            FilledButton(onPressed: _calculate, child: const Text('=')),
          ],
        ),
      ],
    ),
  );
}

class _ClockTile extends StatefulWidget {
  const _ClockTile();
  @override
  State<_ClockTile> createState() => _ClockTileState();
}

class _ClockTileState extends State<_ClockTile> {
  late final Timer _ticker;
  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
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
    final now = DateTime.now();
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            MaterialLocalizations.of(context).formatTimeOfDay(
              TimeOfDay.fromDateTime(now),
              alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(
                context,
              ),
            ),
            style: TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.5,
              color: context.luma.accent,
            ),
          ),
          Text(MaterialLocalizations.of(context).formatFullDate(now)),
          const SizedBox(height: 4),
          Text(now.timeZoneName, style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }
}

class _TimerRuntime {
  _TimerRuntime(this.minutes) : remaining = minutes * 60;
  int minutes;
  int remaining;
  DateTime? deadline;
  Timer? _alarm;

  void refresh() {
    if (deadline == null) return;
    remaining = (deadline!.difference(DateTime.now()).inMilliseconds / 1000)
        .ceil()
        .clamp(0, 86400);
    if (remaining == 0) {
      _alarm?.cancel();
      deadline = null;
      SystemSound.play(SystemSoundType.alert);
    }
  }

  void reset(int durationMinutes) {
    _alarm?.cancel();
    minutes = durationMinutes;
    remaining = minutes * 60;
    deadline = null;
  }

  void toggle() {
    refresh();
    if (deadline != null) {
      _alarm?.cancel();
      deadline = null;
    } else {
      if (remaining == 0) reset(minutes);
      deadline = DateTime.now().add(Duration(seconds: remaining));
      _alarm = Timer(Duration(seconds: remaining), () {
        remaining = 0;
        deadline = null;
        SystemSound.play(SystemSoundType.alert);
      });
    }
  }
}

final _timerRuntimes = <String, _TimerRuntime>{};

class _TimerTile extends StatefulWidget {
  const _TimerTile({required this.id, required this.minutes});
  final String id;
  final int minutes;
  @override
  State<_TimerTile> createState() => _TimerTileState();
}

class _TimerTileState extends State<_TimerTile> {
  late final Timer _ticker;
  late _TimerRuntime _runtime;
  int? _lastRemaining;
  @override
  void initState() {
    super.initState();
    _attach();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted &&
          (_runtime.deadline != null || _lastRemaining != _runtime.remaining)) {
        setState(() {
          _runtime.refresh();
          _lastRemaining = _runtime.remaining;
        });
      }
    });
  }

  void _attach() {
    _runtime = _timerRuntimes.putIfAbsent(
      widget.id,
      () => _TimerRuntime(widget.minutes.clamp(1, 1440)),
    );
    if (_runtime.minutes != widget.minutes) {
      _runtime.reset(widget.minutes.clamp(1, 1440));
    }
    _runtime.refresh();
  }

  @override
  void didUpdateWidget(_TimerTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.id != oldWidget.id || widget.minutes != oldWidget.minutes) {
      _attach();
    }
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${(_runtime.remaining ~/ 60).toString().padLeft(2, '0')}:${(_runtime.remaining % 60).toString().padLeft(2, '0')}',
          style: TextStyle(
            fontSize: 40,
            fontWeight: FontWeight.w800,
            letterSpacing: -1.5,
            color: context.luma.accent,
          ),
        ),
        Text(
          _runtime.remaining == 0
              ? L.of(context).homeTimeIsUp
              : L.of(context).homeTimerHint,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => setState(_runtime.toggle),
              icon: Icon(
                _runtime.deadline == null ? Icons.play_arrow : Icons.pause,
              ),
              label: Text(
                _runtime.deadline == null
                    ? L.of(context).commonStart
                    : L.of(context).commonPause,
              ),
            ),
            TextButton(
              onPressed: () => setState(() => _runtime.reset(widget.minutes)),
              child: Text(L.of(context).commonReset),
            ),
          ],
        ),
      ],
    ),
  );
}

class _FinanceTile extends StatelessWidget {
  const _FinanceTile();
  @override
  Widget build(BuildContext context) {
    final repo = FinanceScope.of(context);
    final hide = SettingsScope.of(context).hideAmounts;
    return StreamBuilder(
      stream: repo.watchTransactions(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text(L.of(context).homeCouldNotLoadFinances);
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final balances = computeBalances(snapshot.data!);
        final t = L.of(context);
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.homeAvailableBalance,
                style: TextStyle(
                  color: context.luma.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .6,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                hide
                    ? '••••••'
                    : context.financeMoney.formatCents(balances.mainCents),
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1,
                  color: context.luma.accent,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                t.homeInPotsAmount(
                  hide
                      ? '••••••'
                      : context.financeMoney.formatCents(
                          balances.potsTotalCents,
                        ),
                ),
              ),
              Text(
                t.homeTotalCashAmount(
                  hide
                      ? '••••••'
                      : context.financeMoney.formatCents(balances.totalCents),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
