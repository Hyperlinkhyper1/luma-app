import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../app/window_controls.dart';
import '../../../finance/finance_scope.dart';
import '../../../l10n/app_localizations.dart';
import '../../../settings/ai_features.dart';
import '../../../settings/settings_scope.dart';
import '../../../sync/sync_scope.dart';
import '../../../theme/luma_theme.dart';
import '../../notes/notebook/notebooks_repository.dart';
import '../../notes/notes_repository.dart';
import '../../plugins/installed/ai_usage/ai_usage_scope.dart';
import '../../plugins/installed/bulletin_board/bulletin_board_scope.dart';
import '../../plugins/installed/calendar/calendar_scope.dart';
import '../../plugins/installed/data_management/data_management_scope.dart';
import '../../plugins/installed/errands/errands_scope.dart';
import '../../plugins/installed/groceries/groceries_scope.dart';
import '../../plugins/installed/mail/mail_scope.dart';
import '../../plugins/installed/mind_map/mind_map_scope.dart';
import '../../plugins/installed/mood_journal/mood_journal_scope.dart';
import '../../plugins/installed/plant_care/plant_care_scope.dart';
import '../../plugins/installed/qr_code_generator/qr_code_scope.dart';
import '../../plugins/installed/recipe_book/recipe_book_scope.dart';
import '../../plugins/installed/school/school_scope.dart';
import '../../plugins/installed/steam_tools/cs2_market_scope.dart';
import '../../plugins/installed/storymaker/storymaker_scope.dart';
import '../../plugins/installed/text_library/text_library_scope.dart';
import '../../plugins/plugin_scope.dart';
import '../ai_key_store.dart';
import '../ai_tools.dart';
import '../assistant_file_policy.dart';
import '../chat_controller.dart';
import '../chat_scope.dart';
import '../companion/companion.dart';
import '../memory/assistant_memory_scope.dart';
import '../sync_ai_tools.dart';
import '../voice/server_voice_input.dart';
import '../web_search_client.dart';
import 'assistant_agent.dart';
import 'connections/calendar_connections.dart';
import 'connections/connected_ai_tools.dart';
import 'connections/luma_library.dart';
import 'island/island_controller.dart';
import 'screen_reader.dart';

/// Owns the [AssistantAgent] for as long as the app runs. It sits above the
/// shell's pages so the agent doesn't depend on the Assistant tab ever
/// having been opened.
class AssistantAgentHost extends StatefulWidget {
  const AssistantAgentHost({
    super.key,
    required this.onNavigate,
    required this.child,
  });

  /// Opens a luma page by the name the assistant's tools use for it.
  final ValueChanged<String> onNavigate;
  final Widget child;

  @override
  State<AssistantAgentHost> createState() => _AssistantAgentHostState();
}

class _AssistantAgentHostState extends State<AssistantAgentHost> {
  AssistantAgent? _agent;
  ServerVoiceInput? _voice;
  IslandController? _island;
  String _language = 'en';
  int _accent = 0;
  late final _calendars = CalendarConnections();
  late final _companion = Companion(
    memory: AssistantMemoryScope.maybeOf(context),
  );
  late final LumaLibrary _library;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Shell tests pump the app without its chat database.
    final chats = ChatScope.maybeOf(context);
    if (chats == null) return;
    final chosen = AssistantMemoryScope.maybeOf(context)?.languageCode;
    _language = chosen == null || chosen == 'auto'
        ? Localizations.localeOf(context).languageCode
        : chosen;
    _accent = context.luma.accent.toARGB32();
    final agent = _agent ??= _create();
    agent.allowed = aiFeaturesEnabled(context);
    _island?.refresh();
  }

  AssistantAgent _create() {
    final voice = _voice = ServerVoiceInput(SyncScope.of(context));
    _library = _createLibrary();
    unawaited(_calendars.refresh());
    final agent = AssistantAgent(
      chats: ChatScope.of(context),
      settings: SettingsScope.of(context),
      createController: _createController,
      screen: ScreenReader.forThisDevice(),
      voice: () => voice.input,
      events: CalendarScope.maybeOf(context)?.watchAll,
      calendars: _calendars,
      companion: _companion,
      language: () => _language,
    );
    unawaited(agent.init());
    if (Platform.isWindows) {
      _island = IslandController(
        agent: agent,
        accent: () => _accent,
        onOpenLuma: () => unawaited(windowShow()),
        onOpenChat: () {
          agent.requestView();
          widget.onNavigate('assistant');
          unawaited(windowShow());
        },
      );
    }
    return agent;
  }

  /// The parts of luma this build has. Read once: the repositories live as
  /// long as the app does.
  LumaLibrary _createLibrary() {
    T? find<T extends InheritedWidget>() =>
        context.getInheritedWidgetOfExactType<T>();
    return LumaLibrary.of(
      notes: NotesRepository(),
      notebooks: NotebooksRepository.instance,
      errands: find<ErrandsScope>()?.repository,
      school: find<SchoolScope>()?.repository,
      board: find<BulletinBoardScope>()?.repository,
      mindMaps: find<MindMapScope>()?.repository,
      texts: find<TextLibraryScope>()?.repository,
      recipes: find<RecipeBookScope>()?.notifier,
      calendar: find<CalendarScope>()?.repository,
      groceries: find<GroceriesScope>()?.repository,
      datasets: find<DataManagementScope>()?.repository,
      plants: find<PlantCareScope>()?.repository,
      stories: find<StorymakerScope>()?.repository,
      mood: find<MoodJournalScope>()?.repository,
    );
  }

  ChatController _createController(AiKeyStore? keys) {
    final sync = SyncScope.of(context);
    final memory = AssistantMemoryScope.maybeOf(context);
    return ChatController(
      repository: ChatScope.of(context),
      keyStore: keys!,
      tools: AiToolRegistry(
        pluginRepository: PluginScope.of(context),
        qrCodeRepository: QrCodeScope.of(context),
        calendarRepository: CalendarScope.of(context),
        notesRepository: NotesRepository(),
        cs2MarketRepository: Cs2MarketScope.of(context),
        financeRepository: FinanceScope.of(context),
        navigate: (destination) {
          widget.onNavigate(destination);
          // Asked for on the island, the page may be behind a closed window.
          if (_agent?.thinking ?? false) unawaited(windowShow());
        },
        memory: memory,
        webSearch: WebSearchClient(syncService: sync),
        syncTools: SyncAiTools(sync, confirm: _confirmSyncEnable),
        connected: ConnectedAiTools(
          library: _library,
          hiddenSources: () => _agent?.config.hiddenSources ?? const {},
          mail: context.getInheritedWidgetOfExactType<MailScope>()?.notifier,
          mailAllowed: () => _agent?.config.readsMail ?? false,
          maxText: () => assistantFilesAllowed(_agent?.settings.selectedPlanId)
              ? 12000
              : 3000,
        ),
        connectedEvents: () async {
          await _calendars.refresh().timeout(
            const Duration(seconds: 20),
            onTimeout: () {},
          );
          return _calendars.events;
        },
      ),
      settings: SettingsScope.of(context),
      syncService: sync,
      aiUsage: AiUsageScope.maybeOf(context),
      memory: memory,
      companion: _companion,
    );
  }

  Future<bool> _confirmSyncEnable(List<String> labels) async {
    if (!mounted) return false;
    if (_agent?.thinking ?? false) await windowShow();
    if (!mounted) return false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) {
        final luma = context.luma;
        final t = L.of(context);
        return AlertDialog(
          backgroundColor: luma.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: luma.border),
          ),
          title: Text(
            t.assistantSyncConfirmTitle(labels.length),
            style: TextStyle(color: luma.textPrimary),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.assistantSyncConfirmBody,
                style: TextStyle(color: luma.textSecondary, fontSize: 14),
              ),
              const SizedBox(height: 12),
              for (final label in labels)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Icon(
                        Icons.cloud_sync_rounded,
                        size: 16,
                        color: luma.accent,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          label,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                t.commonCancel,
                style: TextStyle(color: luma.textSecondary),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                t.assistantSyncConfirmAction,
                style: TextStyle(color: luma.accent),
              ),
            ),
          ],
        );
      },
    );
    return accepted ?? false;
  }

  @override
  void dispose() {
    _island?.dispose();
    _agent?.dispose();
    _voice?.dispose();
    _calendars.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AssistantAgentScope(agent: _agent, child: widget.child);
}
