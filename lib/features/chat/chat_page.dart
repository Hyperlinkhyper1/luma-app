import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;

import '../../account/plan.dart';
import '../../app/server_account_gate.dart';
import '../../app/widgets.dart';
import '../../finance/finance_scope.dart';
import '../../l10n/app_localizations.dart';
import '../../settings/settings_controller.dart';
import '../../settings/settings_scope.dart';
import '../../settings/sync_section.dart';
import '../../sync/sync_scope.dart';
import '../../sync/sync_service.dart';
import '../../theme/luma_theme.dart';
import '../plugins/installed/ai_usage/ai_usage_scope.dart';
import '../plugins/plugin_scope.dart';
import '../plugins/plugin_repository.dart';
import '../plugins/installed/qr_code_generator/qr_code_scope.dart';
import '../plugins/installed/calendar/calendar_repository.dart';
import '../plugins/installed/calendar/calendar_scope.dart';
import '../plugins/installed/steam_tools/cs2_market_scope.dart';
import '../notes/notes_repository.dart';
import 'account/assistant_panels.dart';
import 'ai_key_store.dart';
import 'assistant_compose_mode.dart';
import 'assistant_greeting.dart';
import 'assistant_files.dart';
import 'widgets/assistant_drop_zone.dart';
import 'local_model_store.dart';
import 'ai_tools.dart';
import 'web_search_client.dart';
import 'sync_ai_tools.dart';
import 'chat_controller.dart';
import 'chat_turn_activity.dart';
import 'clipboard_files.dart';
import 'chat_scope.dart';
import 'chat_usage.dart';
import 'code/code_harness_manager.dart';
import 'code/code_sidebar.dart';
import 'code/code_store.dart';
import 'code/code_workspace_view.dart';
import 'memory/assistant_memory_scope.dart';
import 'providers/ai_providers.dart';
import 'providers/local_qwen_client.dart';
import 'data/chat_repository.dart';
import 'routines/assistant_routines_api.dart';
import 'routines/assistant_routines_view.dart';
import 'widgets/assistant_effort_menu.dart';
import 'widgets/assistant_icons.dart';
import 'widgets/assistant_introduction_dialog.dart';
import 'widgets/assistant_model_selector.dart';
import 'live/live_agenda.dart';
import 'live/live_assistant_view.dart';
import 'live/reply_speaker.dart';
import 'voice/server_voice_input.dart';
import 'widgets/chat_input_bar.dart';
import 'widgets/chat_markdown.dart';
import 'widgets/chat_message_list.dart';
import 'widgets/chat_moon.dart';
import 'widgets/chat_usage_meter.dart';
import 'widgets/compose_mode_menu.dart';
import 'widgets/assistant_projects_view.dart';
import 'widgets/assistant_mode_switch.dart';
import 'widgets/assistant_sidebar_transition.dart';
import 'office/assistant_workbench.dart';
import 'widgets/assistant_artifacts_view.dart';
import 'widgets/assistant_file_panel.dart';
import 'widgets/assistant_details_panel.dart';

const _wideBreakpoint = 760.0;

/// Wide enough for the sidebar, the chat column and the details panel.
const _detailsBreakpoint = 1080.0;

/// Phones and tablets: no hover, so row actions stay visible and tap
/// targets grow to finger size.
bool _isTouch(BuildContext context) => switch (Theme.of(context).platform) {
  TargetPlatform.android || TargetPlatform.iOS => true,
  _ => false,
};

/// The AI Assistant tab: chats with the selected hosted provider or the
/// optional local model, with tool use for actions like installing a plugin
/// or generating a QR code on the user's behalf.
class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.onOpenSettings,
    required this.onOpenPlugin,
    required this.onNavigate,
  });

  final VoidCallback onOpenSettings;
  final ValueChanged<String> onOpenPlugin;
  final ValueChanged<String> onNavigate;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  late final Future<AiKeyStore> _storesFuture = _loadKeyStore();
  ChatController? _controller;
  int? _activeConversationId;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  static Future<AiKeyStore> _loadKeyStore() {
    return AiKeyStore.load();
  }

  ChatController _controllerFor(AiKeyStore keyStore) {
    final memory = AssistantMemoryScope.maybeOf(context);
    return _controller ??= ChatController(
      repository: ChatScope.of(context),
      keyStore: keyStore,
      tools: AiToolRegistry(
        pluginRepository: PluginScope.of(context),
        qrCodeRepository: QrCodeScope.of(context),
        calendarRepository: CalendarScope.of(context),
        notesRepository: NotesRepository(),
        cs2MarketRepository: Cs2MarketScope.of(context),
        financeRepository: FinanceScope.of(context),
        navigate: widget.onNavigate,
        memory: memory,
        webSearch: WebSearchClient(syncService: SyncScope.of(context)),
        syncTools: SyncAiTools(
          SyncScope.of(context),
          confirm: _confirmSyncEnable,
        ),
      ),
      settings: SettingsScope.of(context),
      syncService: SyncScope.of(context),
      aiUsage: AiUsageScope.maybeOf(context),
      memory: memory,
    );
  }

  Future<bool> _confirmSyncEnable(List<String> labels) async {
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
  Widget build(BuildContext context) {
    final syncService = SyncScope.of(context);
    return ListenableBuilder(
      listenable: syncService,
      builder: (context, _) {
        if (!syncService.p2pReady &&
            SettingsScope.of(context).aiProviderId != AiProviderId.local.name) {
          return _NoAccountState(syncService: syncService);
        }
        return FutureBuilder<AiKeyStore>(
          future: _storesFuture,
          builder: (context, snap) {
            if (snap.hasError) {
              return _LoadError(error: snap.error!);
            }
            if (!snap.hasData) {
              return const Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
              );
            }
            final keyStore = snap.data!;
            final controller = _controllerFor(keyStore);
            return AssistantWorkbenchScope(
              workbench: controller.workbench,
              child: _ChatBody(
                controller: controller,
                keyStore: keyStore,
                syncService: syncService,
                settings: SettingsScope.of(context),
                activeConversationId: _activeConversationId,
                onSelectConversation: (id) =>
                    setState(() => _activeConversationId = id),
                onOpenSettings: widget.onOpenSettings,
                onOpenPlugin: widget.onOpenPlugin,
              ),
            );
          },
        );
      },
    );
  }
}

/// Shown in place of the assistant until the user has set up a luma account
/// (cloud or local-only — see [SyncService.p2pReady]). The assistant talks to
/// external AI providers, so it's gated behind account creation the same way
/// the rest of the account-scoped surface is.
class _NoAccountState extends StatelessWidget {
  const _NoAccountState({required this.syncService});

  final SyncService syncService;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return Center(
      child: LumaEmptyState(
        icon: Icons.person_add_rounded,
        title: t.assistantNeedsAccountTitle,
        subtitle: t.assistantNeedsAccountBody,
        action: LumaPrimaryButton(
          label: t.assistantSetUpAccount,
          icon: Icons.person_add_rounded,
          onTap: () => showAccountSetupDialog(context, syncService),
        ),
      ),
    );
  }
}

class _ChatBody extends StatefulWidget {
  const _ChatBody({
    required this.controller,
    required this.keyStore,
    required this.syncService,
    required this.settings,
    required this.activeConversationId,
    required this.onSelectConversation,
    required this.onOpenSettings,
    required this.onOpenPlugin,
  });

  final ChatController controller;
  final AiKeyStore keyStore;
  final SyncService syncService;
  final SettingsController settings;
  final int? activeConversationId;
  final ValueChanged<int?> onSelectConversation;
  final VoidCallback onOpenSettings;
  final ValueChanged<String> onOpenPlugin;

  @override
  State<_ChatBody> createState() => _ChatBodyState();
}

class _ChatBodyState extends State<_ChatBody> {
  late String _providerId = widget.settings.aiProviderId;
  late Future<bool> _keyAvailableFuture = _trackCheck(_checkKeyAvailable());

  /// Whether the assistant can be used with the current provider: either a
  /// key is saved locally on this device, or (for Luma Support/Mistral and
  /// Luma AI/Google) the sync server has an operator-configured key that
  /// chats will be proxied through — see [ChatController].
  ///
  /// The on-device model isn't loaded here: it holds ~3 GB once loaded, so
  /// the composer warms it up when the user starts typing instead of on
  /// every visit to the page.
  Future<bool> _checkKeyAvailable() async {
    if (_providerId == AiProviderId.local.name) {
      return LocalModelStore.instance.isInstalled;
    }
    if (await widget.keyStore.readKey(_providerId) != null) return true;
    if (_providerId == AiProviderId.mistral.name) {
      return widget.syncService.mistralKeyConfiguredOnServer();
    }
    if (_providerId == AiProviderId.google.name) {
      final status = await widget.syncService.aiStatus();
      return status?.googleConfigured ?? false;
    }
    return false;
  }

  late bool _serverReady = widget.syncService.serverReady;
  bool _checking = false;
  bool _available = false;

  @override
  void initState() {
    super.initState();
    widget.settings.addListener(_onSettingsChanged);
    LocalModelStore.instance.addListener(_onLocalModelChanged);
    widget.syncService.addListener(_onSyncChanged);
    AiKeyStore.changes.addListener(_recheckKey);
  }

  @override
  void dispose() {
    widget.settings.removeListener(_onSettingsChanged);
    LocalModelStore.instance.removeListener(_onLocalModelChanged);
    widget.syncService.removeListener(_onSyncChanged);
    AiKeyStore.changes.removeListener(_recheckKey);
    super.dispose();
  }

  /// The server-key check above can fail for reasons that pass on their own:
  /// the page opened before the account finished loading, the device was
  /// briefly offline, or its account was waiting for approval. Without a
  /// recheck that one failure stuck to every chat until the app restarted.
  /// Sync notifies on every run (at least every few seconds while signed
  /// in), so retrying here while unavailable heals it shortly after.
  void _onSyncChanged() {
    final ready = widget.syncService.serverReady;
    final readyChanged = ready != _serverReady;
    _serverReady = ready;
    final serverBacked =
        _providerId == AiProviderId.google.name ||
        _providerId == AiProviderId.mistral.name;
    if (!serverBacked || _checking) return;
    final last = _lastCheck;
    final due =
        last == null ||
        DateTime.now().difference(last) >= const Duration(seconds: 15);
    if (readyChanged || (ready && !_available && due)) _recheckKey();
  }

  DateTime? _lastCheck;

  Future<bool> _trackCheck(Future<bool> check) async {
    _checking = true;
    _lastCheck = DateTime.now();
    try {
      return _available = await check;
    } catch (_) {
      _available = false;
      rethrow;
    } finally {
      _checking = false;
    }
  }

  void _onLocalModelChanged() {
    if (_providerId == AiProviderId.local.name) _recheckKey();
  }

  void _onSettingsChanged() {
    if (widget.settings.aiProviderId != _providerId) {
      // Hand the on-device model's RAM/VRAM back when switching away from it.
      if (_providerId == AiProviderId.local.name) LocalQwenClient.release();
      _providerId = widget.settings.aiProviderId;
      _recheckKey();
    }
  }

  void _recheckKey() =>
      setState(() => _keyAvailableFuture = _trackCheck(_checkKeyAvailable()));

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _keyAvailableFuture,
      builder: (context, snap) {
        if (snap.hasError) {
          return _LoadError(error: snap.error!);
        }
        if (snap.connectionState != ConnectionState.done && !snap.hasData) {
          return const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
          );
        }
        return AnimatedBuilder(
          animation: widget.controller,
          builder: (context, _) => _ChatLayout(
            controller: widget.controller,
            keyStore: widget.keyStore,
            syncService: widget.syncService,
            activeConversationId: widget.activeConversationId,
            onSelectConversation: widget.onSelectConversation,
            onOpenPlugin: widget.onOpenPlugin,
            chatUnavailable: snap.data == true
                ? null
                : _NoKeyState(
                    settings: widget.settings,
                    keyStore: widget.keyStore,
                    localModel: _providerId == AiProviderId.local.name,
                    onOpenSettings: isApiKeyProvider(_providerId)
                        ? () => showAssistantPanel(context, AssistantPanel.api)
                        : widget.onOpenSettings,
                    onRecheck: _recheckKey,
                  ),
          ),
        );
      },
    );
  }
}

/// Assistant navigation, greeting screen and conversation pane.
class _ChatLayout extends StatefulWidget {
  const _ChatLayout({
    required this.controller,
    required this.keyStore,
    required this.syncService,
    required this.activeConversationId,
    required this.onSelectConversation,
    required this.onOpenPlugin,
    this.chatUnavailable,
  });

  final ChatController controller;
  final AiKeyStore keyStore;
  final SyncService syncService;
  final int? activeConversationId;
  final ValueChanged<int?> onSelectConversation;
  final ValueChanged<String> onOpenPlugin;
  final Widget? chatUnavailable;

  @override
  State<_ChatLayout> createState() => _ChatLayoutState();
}

class _ChatLayoutState extends State<_ChatLayout> {
  static const _introductionMessageLimit = 5;

  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _homeText = TextEditingController();
  final _homeFocus = FocusNode();
  late final _introductionEligibility = ChatScope.of(
    context,
  ).watchHasFewerUserMessages(_introductionMessageLimit);
  bool _sidebarOpen = true;
  bool _detailsOpen = false;
  String _view = 'chat';
  AssistantRoutinesApi? _routinesApi;
  final CodeHarnessManager _codeHarnessManager = CodeHarnessManager();
  CodeStore? _codeStore;
  int? _projectId;
  String? _artifactType;
  final List<AssistantAttachment> _attachments = [];
  int _selectionRevision = 0;
  bool _branching = false;
  ({int conversationId, String text})? _branchDraft;

  /// The + menu mode, kept here so it survives the greeting screen turning
  /// into the new chat's thread.
  AssistantComposeMode _composeMode = AssistantComposeMode.chat;

  /// Pictures are open to every plan. Plan/research require Nova, with
  /// research restricted to the models that can run it.
  AssistantComposeMode _effectiveComposeMode(SettingsController settings) {
    if (_composeMode == AssistantComposeMode.picture) return _composeMode;
    if (!composeModesUnlocked(settings.selectedPlanId)) {
      return AssistantComposeMode.chat;
    }
    if (_composeMode == AssistantComposeMode.deepResearch &&
        !deepResearchAvailable(settings.aiProviderId, settings.aiMode)) {
      return AssistantComposeMode.chat;
    }
    return _composeMode;
  }

  /// The conversation a reply is being fetched for, so the thinking moon
  /// only shows in that chat even if the user wanders to another one.
  int? _pendingConversationId;

  /// The live assistant's own conversation, apart from the one open under
  /// Chat. Its microphone and voice are only set up once it is opened.
  int? _liveConversationId;
  Stream<List<ChatMessageRecord>>? _liveMessages;
  late final Stream<List<EventRecord>>? _liveEvents = CalendarScope.maybeOf(
    context,
  )?.watchAll();
  ServerVoiceInput? _liveVoice;
  ReplySpeaker? _liveSpeaker;

  @override
  void initState() {
    super.initState();
    CodeStore.load().then((store) {
      if (mounted) setState(() => _codeStore = store);
    });
  }

  @override
  void dispose() {
    _codeHarnessManager.dispose();
    _liveVoice?.dispose();
    _liveSpeaker?.dispose();
    _homeText.dispose();
    _homeFocus.dispose();
    super.dispose();
  }

  Future<void> _select(int? id, {String? draft}) async {
    final revision = ++_selectionRevision;
    _scaffoldKey.currentState?.closeDrawer();
    widget.onSelectConversation(id);
    setState(() {
      _view = 'chat';
      _attachments.clear();
      _projectId = null;
      _branchDraft = id == null || draft == null
          ? null
          : (conversationId: id, text: draft);
      if (draft != null) {
        _composeMode = AssistantComposeMode.chat;
        _artifactType = null;
      }
    });
    if (id != null) {
      final project = await ChatScope.of(context).projectForConversation(id);
      if (mounted && revision == _selectionRevision) {
        setState(() => _projectId = project?.id);
      }
    }
  }

  Future<void> _branchFromMessage(
    ChatMessageRecord message, {
    bool edit = false,
  }) async {
    final conversationId = message.conversationId;
    final revision = _selectionRevision;
    bool stillInChat() =>
        _canChangeChat(revision) &&
        widget.activeConversationId == conversationId;
    if (_branching || !stillInChat()) return;

    final repo = ChatScope.of(context);
    final t = L.of(context);
    void showFailure() {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(t.assistantBranchFailed)));
    }

    _branching = true;
    try {
      final source = await repo.loadConversation(conversationId);
      if (!stillInChat()) return;
      if (source == null) {
        showFailure();
        return;
      }
      final branchId = await repo.branchConversation(
        conversationId,
        message.id,
        title: t.assistantBranchTitle(
          source.title.trim().isEmpty
              ? t.assistantNewConversation
              : source.title,
        ),
        includeMessage: !edit,
      );
      if (!stillInChat()) return;
      if (branchId == null) {
        showFailure();
        return;
      }
      await _select(branchId, draft: edit ? message.content : null);
    } catch (_) {
      if (stillInChat()) showFailure();
    } finally {
      _branching = false;
    }
  }

  void _openProjects([int? id]) {
    _selectionRevision++;
    _scaffoldKey.currentState?.closeDrawer();
    setState(() {
      _view = 'projects';
      _projectId = id;
      _attachments.clear();
    });
  }

  Widget _routines() => ListenableBuilder(
    listenable: widget.syncService,
    builder: (context, _) {
      final sync = widget.syncService;
      if (!sync.serverReady) {
        _routinesApi = null;
        final t = L.of(context);
        return ServerAccountRequired(
          title: t.assistantRoutinesTitle,
          description: t.assistantRoutinesSubtitle,
          icon: Icons.schedule_outlined,
        );
      }
      if (_routinesApi?.belongsToCurrentSession != true) {
        _routinesApi = AssistantRoutinesApi(syncService: sync);
      }
      final api = _routinesApi!;
      return AssistantRoutinesView(
        key: ObjectKey(api),
        api: api,
        serverReady: true,
      );
    },
  );

  AssistantMode get _assistantMode => switch (_view) {
    'assistant' => AssistantMode.assistant,
    'code' => AssistantMode.code,
    _ => AssistantMode.chat,
  };

  void _setAssistantMode(AssistantMode mode) {
    final target = switch (mode) {
      AssistantMode.chat => 'chat',
      AssistantMode.assistant => 'assistant',
      AssistantMode.code => 'code',
    };
    if (_view == target) return;
    _scaffoldKey.currentState?.closeDrawer();
    setState(() => _view = target);
  }

  void _createArtifact(String type, String? prompt) {
    _selectionRevision++;
    widget.onSelectConversation(null);
    setState(() {
      _view = 'chat';
      _projectId = null;
      _attachments.clear();
      _composeMode = AssistantComposeMode.chat;
      _artifactType = type;
    });
    final text = prompt ?? '';
    _homeText.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _homeFocus.requestFocus();
    });
  }

  void _newProjectChat(int id) {
    _selectionRevision++;
    widget.onSelectConversation(null);
    setState(() {
      _view = 'chat';
      _projectId = id;
      _attachments.clear();
    });
  }

  bool _canChangeChat(int revision) =>
      mounted &&
      revision == _selectionRevision &&
      _view == 'chat' &&
      !widget.controller.isSending;

  Future<void> _upload() async {
    final revision = _selectionRevision;
    final settings = SettingsScope.of(context);
    if (!_canChangeChat(revision) ||
        !assistantFilesAllowed(settings.selectedPlanId)) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final t = L.of(context);
    final picture =
        _effectiveComposeMode(settings) == AssistantComposeMode.picture;
    final supportsImages = await widget.controller.supportsImageInput(
      mode: _effectiveComposeMode(settings),
    );
    if (!_canChangeChat(revision) || !messenger.mounted) return;
    if (picture && !supportsImages) {
      messenger.showSnackBar(
        SnackBar(content: Text(t.assistantPictureNoReferenceImages)),
      );
      return;
    }
    final picked = await FilePicker.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: [
        if (!picture) ...AssistantAttachment.textExtensions,
        if (!picture) ...AssistantAttachment.localFileExtensions,
        if (supportsImages || !picture) ...AssistantAttachment.imageExtensions,
      ],
    );
    if (picked == null || !_canChangeChat(revision) || !messenger.mounted) {
      return;
    }
    if (picked.files.any((file) => file.path == null)) {
      messenger.showSnackBar(SnackBar(content: Text(t.assistantFileNotOpened)));
      return;
    }
    await _attachFiles([
      for (final file in picked.files) File(file.path!),
    ], revision);
  }

  /// Ctrl+V in the composer: attaches files copied in Explorer, or a copied
  /// picture, when the clipboard holds any. Text pastes on its own.
  Future<void> _paste() async {
    final revision = _selectionRevision;
    final settings = SettingsScope.of(context);
    if (!_canChangeChat(revision) ||
        !assistantFilesAllowed(settings.selectedPlanId)) {
      return;
    }
    final unsupportedMessage = L.of(context).assistantPasteUnsupported;
    final files = await ClipboardFiles.read();
    if (files.isEmpty || !_canChangeChat(revision)) return;
    await _attachFromOutside(files, unsupportedMessage, revision);
  }

  /// Files dragged onto the chat from Explorer or a file manager.
  Future<void> _drop(List<File> files) async {
    final revision = _selectionRevision;
    if (!_canChangeChat(revision) ||
        !assistantFilesAllowed(SettingsScope.of(context).selectedPlanId)) {
      return;
    }
    await _attachFromOutside(
      files,
      L.of(context).assistantDropUnsupported,
      revision,
    );
  }

  /// Attaches the pasted or dropped [files] this compose mode can take,
  /// showing [unsupportedMessage] when none of them can be.
  Future<void> _attachFromOutside(
    List<File> files,
    String unsupportedMessage,
    int revision,
  ) async {
    final settings = SettingsScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final mode = _effectiveComposeMode(settings);
    final picture = mode == AssistantComposeMode.picture;
    final supportsImages = await widget.controller.supportsImageInput(
      mode: mode,
    );
    if (!_canChangeChat(revision) || !messenger.mounted) return;
    final allowed = {
      if (!picture) ...AssistantAttachment.textExtensions,
      if (!picture) ...AssistantAttachment.localFileExtensions,
      if (supportsImages || !picture) ...AssistantAttachment.imageExtensions,
    };
    final usable = [
      for (final file in files)
        if (allowed.contains(
          p.extension(file.path).replaceFirst('.', '').toLowerCase(),
        ))
          file,
    ];
    if (usable.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(unsupportedMessage)));
      return;
    }
    await _attachFiles(usable, revision);
  }

  Future<void> _attachFiles(List<File> files, int revision) async {
    final settings = SettingsScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (_attachments.length + files.length > 3) {
        throw const FormatException('Choose up to three attachments.');
      }
      final loaded = <AssistantAttachment>[];
      for (final file in files) {
        loaded.add(await AssistantAttachment.fromFile(file));
        if (!_canChangeChat(revision)) return;
      }
      if (!assistantFilesAllowed(settings.selectedPlanId)) return;
      if (_attachments.length + loaded.length > 3) {
        throw const FormatException('Choose up to three attachments.');
      }
      setState(() => _attachments.addAll(loaded));
    } catch (error) {
      if (_canChangeChat(revision) && messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text('$error')));
      }
    }
  }

  /// Sends [text] into [conversationId], or — from the greeting screen —
  /// into a brand-new chat, which is only created once there's something to
  /// put in it (so "New chat" never leaves empty conversations behind).
  Future<void> _send(int? conversationId, String text) async {
    if (widget.controller.isSending) return;
    final settings = SettingsScope.of(context);
    final mode = _effectiveComposeMode(settings);
    final id =
        conversationId ??
        await ChatScope.of(context).createConversation(projectId: _projectId);
    if (!mounted) return;
    if (conversationId == null) {
      _selectionRevision++;
      widget.onSelectConversation(id);
    }
    setState(() {
      _pendingConversationId = id;
      if (_branchDraft?.conversationId == id) _branchDraft = null;
    });
    try {
      await widget.controller.sendMessage(
        id,
        text,
        mode: mode,
        artifactType: assistantFilesAllowed(settings.selectedPlanId)
            ? _artifactType
            : null,
        attachments: assistantFilesAllowed(settings.selectedPlanId)
            ? List.of(_attachments)
            : const [],
      );
      if (mounted) setState(() => _attachments.clear());
    } finally {
      if (mounted) setState(() => _pendingConversationId = null);
    }
  }

  void _selectLive(int? id) {
    _scaffoldKey.currentState?.closeDrawer();
    if (id == _liveConversationId) return;
    setState(() {
      _liveConversationId = id;
      _liveMessages = id == null
          ? null
          : ChatScope.of(context).watchMessages(id);
    });
  }

  /// Sends what was said to the live assistant, starting its conversation
  /// with the first words.
  Future<void> _sendLive(String text) async {
    if (widget.controller.isSending) return;
    final id =
        _liveConversationId ??
        await ChatScope.of(context).createConversation();
    if (!mounted) return;
    _selectLive(id);
    setState(() => _pendingConversationId = id);
    try {
      await widget.controller.sendMessage(id, text);
    } finally {
      if (mounted) setState(() => _pendingConversationId = null);
    }
  }

  Widget _liveAssistant(SettingsController settings) {
    final voice = _liveVoice ??= ServerVoiceInput(widget.syncService);
    final controller = widget.controller;
    final language =
        AssistantMemoryScope.maybeOf(context)?.languageCode ?? 'auto';
    return ListenableBuilder(
      listenable: Listenable.merge([voice, settings]),
      builder: (context, _) => LiveAssistantView(
        name: _displayName(context, widget.syncService),
        messages: _liveMessages,
        events: _liveEvents,
        thinking:
            controller.isSending &&
            _liveConversationId != null &&
            _pendingConversationId == _liveConversationId,
        busy: controller.isSending,
        draft: controller.draftReply,
        turnActivity: controller.turnActivity,
        voice: voice.input,
        speaker: _liveSpeaker ??= ReplySpeaker(),
        speakReplies: settings.assistantSpeaks,
        onSpeakRepliesChanged: settings.setAssistantSpeaks,
        language: language == 'auto'
            ? Localizations.localeOf(context).languageCode
            : language,
        onSend: _sendLive,
        onNew: () => _selectLive(null),
        onOpenChat: () => _select(_liveConversationId),
        onOpenQrPlugin: () => widget.onOpenPlugin('qr-code-generator'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = SettingsScope.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= _wideBreakpoint;
        final touch = _isTouch(context);
        final activeId = widget.activeConversationId;
        final editDraft = _branchDraft?.conversationId == activeId
            ? _branchDraft?.text
            : null;
        final workbench = widget.controller.workbench;
        final showsFile = switch (_view) {
          'chat' => workbench.showsIn(activeId),
          'assistant' => workbench.showsIn(_liveConversationId),
          'code' => false,
          _ => workbench.hasFile,
        };
        final sidebar = AssistantSidebar(
          activeConversationId: _view == 'routines' ? null : activeId,
          syncService: widget.syncService,
          onSelect: _select,
          onOpenPlugin: widget.onOpenPlugin,
          onProjects: () => _openProjects(),
          onOpenProject: _openProjects,
          selectedProjectId: _view == 'projects' ? _projectId : null,
          onArtifacts: () {
            _scaffoldKey.currentState?.closeDrawer();
            setState(() => _view = 'artifacts');
          },
          onRoutines: () {
            _selectionRevision++;
            _scaffoldKey.currentState?.closeDrawer();
            setState(() => _view = 'routines');
          },
          selectedView: _view,
          onAssistantModeChanged: _setAssistantMode,
          liveConversationId: _liveConversationId,
          onSelectLive: _selectLive,
          liveEvents: _liveEvents,
          codeStore: _codeStore,
          codeHarnessManager: _codeHarnessManager,
          onCollapse: wide
              ? () => setState(() => _sidebarOpen = false)
              : () => _scaffoldKey.currentState?.closeDrawer(),
        );

        final composer = _ChatComposer(
          conversationId: activeId,
          onOpenPlugin: widget.onOpenPlugin,
          controller: widget.controller,
          keyStore: widget.keyStore,
          syncService: widget.syncService,
          settings: settings,
          textController: activeId == null ? _homeText : null,
          initialText: editDraft,
          focusNode: activeId == null ? _homeFocus : null,
          hintText: activeId == null
              ? L.of(context).assistantHowCanIHelp
              : null,
          minLines: activeId == null && wide ? 2 : 1,
          homeLayout: activeId == null,
          projectPicker: activeId == null
              ? _HomeProjectPicker(
                  projectId: _projectId,
                  onChanged: (id) => setState(() => _projectId = id),
                )
              : null,
          // On a phone, open the keyboard only for an explicit edit.
          autofocus: !touch || editDraft != null,
          composeMode: _effectiveComposeMode(settings),
          onComposeModeChanged: (mode) => setState(() => _composeMode = mode),
          onSend: (text) => _send(activeId, text),
          artifactType: assistantFilesAllowed(settings.selectedPlanId)
              ? _artifactType
              : null,
          onArtifactTypeChanged: (type) => setState(() => _artifactType = type),
          attachments: assistantFilesAllowed(settings.selectedPlanId)
              ? _attachments
              : const [],
          onRemoveAttachment: (a) => setState(() => _attachments.remove(a)),
          onUpload: _upload,
          onPaste: _paste,
        );

        final Widget body = _view == 'assistant'
            ? widget.chatUnavailable ?? _liveAssistant(settings)
            : _view == 'code'
            ? (_codeStore == null
                  ? const Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      ),
                    )
                  : CodeWorkspaceView(
                      store: _codeStore!,
                      harnessManager: _codeHarnessManager,
                    ))
            : _view == 'projects'
            ? AssistantProjectsView(
                repository: ChatScope.of(context),
                projectId: _projectId,
                onOpenProject: _openProjects,
                onOpenChat: _select,
                onNewChat: _newProjectChat,
              )
            : _view == 'artifacts'
            ? AssistantArtifactsView(
                repository: ChatScope.of(context),
                onOpenChat: _select,
                onCreate:
                    assistantFilesAllowed(settings.selectedPlanId) &&
                        widget.chatUnavailable == null
                    ? _createArtifact
                    : null,
              )
            : _view == 'routines'
            ? _routines()
            : widget.chatUnavailable ??
                  (activeId == null
                      ? _HomeView(
                          syncService: widget.syncService,
                          composer: composer,
                          pinComposer: !wide,
                          introductionEligibility: _introductionEligibility,
                          controller: widget.controller,
                          onSuggestion: (prompt) {
                            _homeText.value = TextEditingValue(
                              text: prompt,
                              selection: TextSelection.collapsed(
                                offset: prompt.length,
                              ),
                            );
                            _homeFocus.requestFocus();
                          },
                        )
                      : _ConversationThread(
                          key: ValueKey(activeId),
                          conversationId: activeId,
                          thinking:
                              widget.controller.isSending &&
                              _pendingConversationId == activeId,
                          draft: widget.controller.draftReply,
                          activity: widget.controller.activity,
                          turnActivity: widget.controller.turnActivity,
                          composer: composer,
                          onOpenPlugin: widget.onOpenPlugin,
                          onBranch: widget.controller.isSending
                              ? null
                              : _branchFromMessage,
                          onEdit: widget.controller.isSending
                              ? null
                              : (message) =>
                                    _branchFromMessage(message, edit: true),
                        ));

        final showDetails =
            constraints.maxWidth >= _detailsBreakpoint &&
            _view == 'chat' &&
            activeId != null &&
            widget.chatUnavailable == null &&
            !showsFile;

        Widget chatPane({required bool sidePreview}) {
          final main = AssistantDropZone(
            enabled:
                _view == 'chat' &&
                widget.chatUnavailable == null &&
                assistantFilesAllowed(settings.selectedPlanId),
            onFiles: _drop,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _TitleBar(
                  activeConversationId: _view == 'chat' ? activeId : null,
                  showSidebarButton: !wide || !_sidebarOpen,
                  showNewChatButton: !wide || !_sidebarOpen,
                  onToggleSidebar: wide
                      ? () => setState(() => _sidebarOpen = true)
                      : () => _scaffoldKey.currentState?.openDrawer(),
                  onSelect: _select,
                  assistantMode: _assistantMode,
                  onAssistantModeChanged: _setAssistantMode,
                  detailsOpen: _detailsOpen,
                  onToggleDetails: showDetails
                      ? () => setState(() => _detailsOpen = !_detailsOpen)
                      : null,
                  onOpenPreview: !sidePreview && showsFile
                      ? () => showAssistantFilePreview(context, workbench)
                      : null,
                ),
                if (_view == 'chat' && _projectId != null && activeId != null)
                  StreamBuilder<List<ChatProjectRecord>>(
                    stream: ChatScope.of(context).watchProjects(),
                    builder: (context, snap) {
                      final project = snap.data
                          ?.where((p) => p.id == _projectId)
                          .firstOrNull;
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 16),
                          child: TextButton.icon(
                            onPressed: () => _openProjects(_projectId),
                            icon: const Icon(Icons.folder_outlined, size: 16),
                            label: Text(project?.name ?? 'Project'),
                          ),
                        ),
                      );
                    },
                  ),
                Expanded(child: body),
              ],
            ),
          );
          return AssistantFilePanelLayout(sidePanel: sidePreview, child: main);
        }

        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: Colors.transparent,
          // The app shell's own Scaffold already lifts its body above the
          // keyboard; resizing here too would leave a keyboard-sized gap.
          resizeToAvoidBottomInset: false,
          drawerEdgeDragWidth: touch ? 32 : null,
          drawer: wide
              ? null
              : Drawer(
                  width: math.min(300, constraints.maxWidth * 0.86),
                  backgroundColor: context.luma.rail,
                  shape: const RoundedRectangleBorder(),
                  // The drawer opens below the app's tab strip, which already
                  // clears the status bar, so a top inset would only add a gap.
                  child: SafeArea(top: false, child: sidebar),
                ),
          body: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AssistantSidebarTransition(
                      open: _sidebarOpen,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: context.luma.rail,
                          border: Border(
                            right: BorderSide(color: context.luma.border),
                          ),
                        ),
                        child: sidebar,
                      ),
                    ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, workspace) {
                          final sidePreview =
                              showDetails ||
                              workspace.maxWidth >=
                                  assistantFilePanelBreakpoint -
                                      assistantSidebarWidth;
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: chatPane(sidePreview: sidePreview),
                              ),
                              if (sidePreview)
                                AssistantFilePanelSlot(
                                  workbench: workbench,
                                  availableWidth: constraints.maxWidth,
                                  conversationId: _view == 'assistant'
                                      ? _liveConversationId
                                      : activeId,
                                  anyConversation:
                                      _view != 'chat' && _view != 'assistant',
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                    if (showDetails)
                      AssistantSidebarTransition(
                        open: _detailsOpen,
                        width: assistantDetailsPanelWidth,
                        alignment: Alignment.topRight,
                        child: _projectId == null
                            ? AssistantDetailsPanel(
                                conversationId: activeId,
                                settings: settings,
                                composeMode: _effectiveComposeMode(settings),
                                onClose: () =>
                                    setState(() => _detailsOpen = false),
                              )
                            : StreamBuilder<List<ChatProjectRecord>>(
                                stream: ChatScope.of(context).watchProjects(),
                                builder: (context, snap) =>
                                    AssistantDetailsPanel(
                                      conversationId: activeId,
                                      settings: settings,
                                      composeMode: _effectiveComposeMode(
                                        settings,
                                      ),
                                      projectName: snap.data
                                          ?.where((p) => p.id == _projectId)
                                          .firstOrNull
                                          ?.name,
                                      onClose: () =>
                                          setState(() => _detailsOpen = false),
                                    ),
                              ),
                      ),
                  ],
                )
              : chatPane(sidePreview: false),
        );
      },
    );
  }
}

/// The chat sidebar: collapse toggle, "New chat", a search box, Starred and
/// Recents sections, and the signed-in account at the foot.
class AssistantSidebar extends StatefulWidget {
  const AssistantSidebar({
    super.key,
    required this.activeConversationId,
    required this.syncService,
    required this.onSelect,
    required this.onCollapse,
    required this.onOpenPlugin,
    required this.onProjects,
    required this.onOpenProject,
    required this.onArtifacts,
    required this.onRoutines,
    required this.selectedView,
    required this.onAssistantModeChanged,
    this.liveConversationId,
    this.onSelectLive,
    this.liveEvents,
    this.codeStore,
    this.codeHarnessManager,
    this.selectedProjectId,
  });

  final int? activeConversationId;
  final SyncService syncService;
  final ValueChanged<int?> onSelect;
  final VoidCallback onCollapse;
  final ValueChanged<String> onOpenPlugin;
  final VoidCallback onProjects;
  final ValueChanged<int> onOpenProject;
  final int? selectedProjectId;
  final VoidCallback onArtifacts;
  final VoidCallback onRoutines;
  final String selectedView;

  /// Called when the user switches between Chat, Assistant, and Code.
  final ValueChanged<AssistantMode> onAssistantModeChanged;

  /// The conversation the live assistant is in, how to put it in another,
  /// and the calendar it shows today from.
  final int? liveConversationId;
  final ValueChanged<int?>? onSelectLive;
  final Stream<List<EventRecord>>? liveEvents;
  final CodeStore? codeStore;
  final CodeHarnessManager? codeHarnessManager;

  @override
  State<AssistantSidebar> createState() => _SidebarState();
}

class _SidebarState extends State<AssistantSidebar> {
  final _search = TextEditingController();
  String _query = '';
  late bool _moreOpen = widget.selectedView == 'routines';
  Stream<List<ChatConversationRecord>>? _liveRecents;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = ChatScope.of(context);
    final luma = context.luma;
    final t = L.of(context);
    final mode = switch (widget.selectedView) {
      'assistant' => AssistantMode.assistant,
      'code' => AssistantMode.code,
      _ => AssistantMode.chat,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
          child: Row(
            children: [
              _IconAction(
                icon: const AssistantIcon(AssistantGlyph.panel),
                tooltip: t.assistantToggleSidebar,
                onTap: widget.onCollapse,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: AssistantModeSwitch(
                    mode: mode,
                    onChanged: widget.onAssistantModeChanged,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (mode == AssistantMode.assistant)
          Expanded(child: _liveSidebar(context, repo))
        else if (mode == AssistantMode.code)
          Expanded(
            child:
                widget.codeStore != null && widget.codeHarnessManager != null
                ? CodeSidebar(
                    store: widget.codeStore!,
                    harnessManager: widget.codeHarnessManager!,
                  )
                : const SizedBox.shrink(),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
            child: SizedBox(
              height: 36,
              child: TextField(
                controller: _search,
                onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                style: TextStyle(color: luma.textPrimary, fontSize: 13.5),
                cursorColor: luma.accent,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: t.assistantSearchChats,
                  hintStyle: TextStyle(color: luma.textMuted, fontSize: 13.5),
                  prefixIcon: AssistantIcon(
                    AssistantGlyph.search,
                    size: 17,
                    color: luma.textMuted,
                  ),
                  prefixIconConstraints: const BoxConstraints(minWidth: 40),
                  filled: true,
                  fillColor: luma.background.withValues(alpha: 0.6),
                  contentPadding: const EdgeInsets.symmetric(vertical: 9),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(0, 0, 0, 12),
              children: [
                _navigation(
                  AssistantIcon(AssistantGlyph.newChat, color: luma.accent),
                  'New',
                  () => widget.onSelect(null),
                ),
                _navigation(
                  const AssistantIcon(AssistantGlyph.projects),
                  'Projects',
                  widget.onProjects,
                  selected: widget.selectedView == 'projects',
                ),
                _navigation(
                  const AssistantIcon(AssistantGlyph.artifacts),
                  'Artifacts',
                  widget.onArtifacts,
                  selected: widget.selectedView == 'artifacts',
                ),
                _navigation(
                  const AssistantIcon(AssistantGlyph.customize),
                  'Customize',
                  () => showAssistantPanel(
                    context,
                    AssistantPanel.settings,
                    onOpenPlugin: widget.onOpenPlugin,
                    onOpenChat: widget.onSelect,
                  ),
                ),
                _navigation(
                  AnimatedRotation(
                    turns: _moreOpen ? 0.25 : 0,
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOutCubic,
                    child: const AssistantIcon(AssistantGlyph.chevron),
                  ),
                  t.commonMore,
                  () => setState(() => _moreOpen = !_moreOpen),
                ),
                if (_moreOpen) ...[
                  _navigation(
                    const Icon(Icons.schedule_outlined),
                    t.assistantRoutinesTitle,
                    widget.onRoutines,
                    selected: widget.selectedView == 'routines',
                  ),
                  _navigation(
                    const AssistantIcon(AssistantGlyph.agents),
                    t.assistantMenuAgents,
                    () => showAssistantPanel(
                      context,
                      AssistantPanel.agents,
                      onOpenPlugin: widget.onOpenPlugin,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                StreamData<List<ChatProjectRecord>>(
                  stream: repo.watchProjects(),
                  builder: (context, allProjects) =>
                      StreamData<List<ChatConversationRecord>>(
                        stream: repo.watchConversations(query: _query),
                        builder: (context, conversations) {
                          final projects = _query.isEmpty
                              ? allProjects
                              : allProjects
                                    .where(
                                      (p) =>
                                          p.name.toLowerCase().contains(_query),
                                    )
                                    .toList();
                          final visible = _query.isEmpty
                              ? conversations
                                    .where((c) => c.projectId == null)
                                    .toList()
                              : conversations;
                          if (visible.isEmpty && projects.isEmpty) {
                            return Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                _query.isEmpty
                                    ? t.assistantNoChats
                                    : t.assistantNoMatches,
                                style: TextStyle(
                                  color: luma.textMuted,
                                  fontSize: 13,
                                ),
                              ),
                            );
                          }
                          final starred = visible.where((c) => c.pinned).toList();
                          final recents = visible
                              .where((c) => !c.pinned)
                              .toList();
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (projects.isNotEmpty) ...[
                                  _SectionLabel(t.assistantProjectsTitle),
                                  for (final p in projects) _projectTile(p),
                                  const SizedBox(height: 10),
                                ],
                                if (starred.isNotEmpty) ...[
                                  _SectionLabel(t.assistantStarred),
                                  for (final c in starred) _tile(c),
                                  const SizedBox(height: 10),
                                ],
                                if (recents.isNotEmpty) ...[
                                  _SectionLabel(t.assistantRecents),
                                  for (final c in recents) _tile(c),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                ),
              ],
            ),
          ),
        ],
        Divider(height: 1, color: luma.border),
        _AccountFooter(
          syncService: widget.syncService,
          onOpenPlugin: widget.onOpenPlugin,
          onOpenChat: widget.onSelect,
        ),
      ],
    );
  }

  Widget _navigation(
    Widget icon,
    String label,
    VoidCallback onTap, {
    bool selected = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: _SidebarRow(
      onTap: onTap,
      selected: selected,
      child: Row(
        children: [
          IconTheme.merge(
            data: IconThemeData(
              size: 19,
              color: selected
                  ? context.luma.textPrimary
                  : context.luma.textSecondary,
            ),
            child: icon,
          ),
          const SizedBox(width: 12),
          Text(
            label,
            style: TextStyle(color: context.luma.textPrimary, fontSize: 14),
          ),
        ],
      ),
    ),
  );

  Widget _projectTile(ChatProjectRecord p) {
    final luma = context.luma;
    final selected = p.id == widget.selectedProjectId;
    return _SidebarRow(
      selected: selected,
      onTap: () => widget.onOpenProject(p.id),
      child: Row(
        children: [
          if (p.icon != null)
            ProjectAvatar(name: p.name, icon: p.icon, size: 18, radius: 5)
          else
            AssistantIcon(
              AssistantGlyph.projects,
              size: 17,
              color: selected ? luma.textPrimary : luma.textSecondary,
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              p.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: TextStyle(
                color: selected ? luma.textPrimary : luma.textSecondary,
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(ChatConversationRecord c, {bool live = false}) {
    final active = live
        ? widget.liveConversationId
        : widget.activeConversationId;
    final select = live
        ? widget.onSelectLive ?? widget.onSelect
        : widget.onSelect;
    return _ConversationTile(
      conversation: c,
      selected: c.id == active,
      onTap: () => select(c.id),
      onMenu: (position) => _showConversationMenu(
        context,
        position,
        c,
        activeConversationId: active,
        onSelect: select,
      ),
    );
  }

  /// Beside the live assistant: what is on the calendar today, and the
  /// conversations it can pick up again.
  Widget _liveSidebar(BuildContext context, ChatRepository repo) {
    final t = L.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
      children: [
        _SectionLabel(t.commonToday),
        StreamBuilder<List<EventRecord>>(
          stream: widget.liveEvents,
          builder: (context, snap) => _LiveToday(
            LiveAgenda.of(snap.data ?? const [], DateTime.now()),
          ),
        ),
        const SizedBox(height: 14),
        StreamBuilder<List<ChatConversationRecord>>(
          stream: _liveRecents ??= repo.watchConversations(),
          builder: (context, snap) {
            final recents = [...?snap.data]
              ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
            if (recents.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SectionLabel(t.livePickUp),
                for (final c in recents.take(8)) _tile(c, live: true),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Today's events as sidebar rows: when, and what.
class _LiveToday extends StatelessWidget {
  const _LiveToday(this.agenda);

  final LiveAgenda agenda;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    if (agenda.today.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(10, 2, 10, 4),
        child: Text(
          t.liveBriefingEmpty,
          style: TextStyle(color: luma.textSecondary, fontSize: 13, height: 1.4),
        ),
      );
    }
    return Column(
      children: [
        for (final event in agenda.today)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: Color(event.color),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    event.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: !event.allDay && event.end.isBefore(agenda.now)
                          ? luma.textMuted
                          : luma.textPrimary,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  event.allDay
                      ? t.calendarAllDay
                      : LiveAgenda.timeOf(context, event.start),
                  style: TextStyle(
                    color: luma.textMuted,
                    fontSize: 12.5,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
      child: Text(
        text,
        style: TextStyle(
          color: context.luma.textMuted,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

/// A hoverable, rounded sidebar row.
class _SidebarRow extends StatefulWidget {
  const _SidebarRow({
    required this.child,
    required this.onTap,
    this.selected = false,
    this.onSecondaryTap,
    this.onLongPress,
    this.onHover,
  });

  final Widget child;
  final VoidCallback onTap;
  final bool selected;
  final void Function(Offset globalPosition)? onSecondaryTap;
  final VoidCallback? onLongPress;
  final ValueChanged<bool>? onHover;

  @override
  State<_SidebarRow> createState() => _SidebarRowState();
}

class _SidebarRowState extends State<_SidebarRow> {
  bool _hovering = false;

  void _setHover(bool value) {
    setState(() => _hovering = value);
    widget.onHover?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => _setHover(true),
      onExit: (_) => _setHover(false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onSecondaryTapDown: widget.onSecondaryTap == null
            ? null
            : (d) => widget.onSecondaryTap!(d.globalPosition),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          height: _isTouch(context) ? 44 : 36,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: widget.selected
                ? luma.surfaceHover
                : _hovering
                ? luma.surfaceHover.withValues(alpha: 0.6)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

class _ConversationTile extends StatefulWidget {
  const _ConversationTile({
    required this.conversation,
    required this.selected,
    required this.onTap,
    required this.onMenu,
  });

  final ChatConversationRecord conversation;
  final bool selected;
  final VoidCallback onTap;

  /// Opens the rename/star/delete menu; null anchors it mid-screen.
  final void Function(Offset? globalPosition) onMenu;

  @override
  State<_ConversationTile> createState() => _ConversationTileState();
}

class _ConversationTileState extends State<_ConversationTile> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final showMenuButton = _hovering || widget.selected || _isTouch(context);
    return _SidebarRow(
      selected: widget.selected,
      onTap: widget.onTap,
      onHover: (v) => setState(() => _hovering = v),
      onLongPress: () => widget.onMenu(null),
      onSecondaryTap: widget.onMenu,
      child: Row(
        children: [
          Expanded(
            child: Text(
              widget.conversation.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: TextStyle(
                color: widget.selected ? luma.textPrimary : luma.textSecondary,
                fontSize: 13.5,
                fontWeight: widget.selected ? FontWeight.w500 : FontWeight.w400,
              ),
            ),
          ),
          if (showMenuButton)
            Builder(
              builder: (buttonContext) => _IconAction(
                icon: const AssistantIcon(AssistantGlyph.more),
                size: 26,
                onTap: () {
                  final box = buttonContext.findRenderObject()! as RenderBox;
                  widget.onMenu(
                    box.localToGlobal(box.size.bottomLeft(Offset.zero)),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// The signed-in account at the bottom of the sidebar: an initial avatar,
/// the account name, plan and email. Clicking it opens the account menu —
/// Usage, Settings and Agents — upward from the footer, as in the Claude app.
class _AccountFooter extends StatefulWidget {
  const _AccountFooter({
    required this.syncService,
    required this.onOpenPlugin,
    required this.onOpenChat,
  });
  final SyncService syncService;
  final ValueChanged<String> onOpenPlugin;
  final ValueChanged<int> onOpenChat;

  @override
  State<_AccountFooter> createState() => _AccountFooterState();
}

class _AccountFooterState extends State<_AccountFooter> {
  bool _hovering = false;

  void _openMenu() {
    final box = context.findRenderObject()! as RenderBox;
    showAssistantAccountMenu(
      context,
      footerRect: box.localToGlobal(Offset.zero) & box.size,
      email: widget.syncService.email,
      onOpenPlugin: widget.onOpenPlugin,
      onOpenChat: widget.onOpenChat,
    );
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final email = widget.syncService.email;
    final name = _displayName(context, widget.syncService) ?? 'luma';
    final settings = SettingsScope.of(context);
    final plan = planById(settings.selectedPlanId);
    final avatarPath = settings.avatarPath;
    final avatar = avatarPath != null && File(avatarPath).existsSync()
        ? avatarPath
        : null;
    return Padding(
      padding: const EdgeInsets.all(6),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovering = true),
        onExit: (_) => setState(() => _hovering = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _openMenu,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
            decoration: BoxDecoration(
              color: _hovering
                  ? luma.surfaceHover.withValues(alpha: 0.6)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: luma.accentSubtle,
                    shape: BoxShape.circle,
                    image: avatar == null
                        ? null
                        : DecorationImage(
                            image: ResizeImage(
                              FileImage(File(avatar)),
                              width:
                                  (30 * MediaQuery.devicePixelRatioOf(context))
                                      .ceil(),
                            ),
                            fit: BoxFit.cover,
                          ),
                  ),
                  child: avatar != null
                      ? null
                      : Text(
                          name.characters.first.toUpperCase(),
                          style: TextStyle(
                            color: luma.accent,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        email == null ? plan.name : '${plan.name} · $email',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: luma.textMuted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                AssistantIcon(
                  AssistantGlyph.unfold,
                  size: 17,
                  color: luma.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The name for the greeting and account footer: what the user asked to be
/// called in the assistant's settings, else a best-effort first name — the
/// OS user name on desktop, otherwise the letters leading the account email.
String? _displayName(BuildContext context, SyncService syncService) {
  final callMe = AssistantMemoryScope.maybeOf(context)?.profile.callMe.trim();
  if (callMe != null && callMe.isNotEmpty) return callMe;
  String? raw;
  try {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      raw = Platform.environment['USERNAME'] ?? Platform.environment['USER'];
    }
  } catch (_) {
    raw = null;
  }
  raw ??= syncService.email?.split('@').first;
  final match = RegExp(r'^[A-Za-zÀ-ɏ]+').firstMatch(raw ?? '');
  final word = match?.group(0);
  if (word == null || word.isEmpty) return null;
  return word[0].toUpperCase() + word.substring(1).toLowerCase();
}

/// Small square icon button in the sidebar/title bar style.
class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.size = 32,
    this.selected = false,
  });

  final Widget icon;
  final VoidCallback onTap;
  final String? tooltip;
  final double size;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final target = _isTouch(context) ? math.max(size, 40.0) : size;
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      iconSize: size * 0.56,
      color: selected ? luma.accent : luma.textSecondary,
      style: IconButton.styleFrom(
        backgroundColor: selected ? luma.accentSubtle : null,
        minimumSize: Size.square(target),
        maximumSize: Size.square(target),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      icon: icon,
    );
  }
}

/// The slim bar over the main pane: the sidebar/new-chat buttons when the
/// sidebar is hidden, and the open chat's title as a dropdown for star,
/// rename and delete.
class _TitleBar extends StatelessWidget {
  const _TitleBar({
    required this.activeConversationId,
    required this.showSidebarButton,
    required this.showNewChatButton,
    required this.onToggleSidebar,
    required this.onSelect,
    required this.assistantMode,
    required this.onAssistantModeChanged,
    this.detailsOpen = false,
    this.onToggleDetails,
    this.onOpenPreview,
  });

  final int? activeConversationId;
  final bool showSidebarButton;
  final bool showNewChatButton;
  final VoidCallback onToggleSidebar;
  final ValueChanged<int?> onSelect;
  final AssistantMode assistantMode;
  final ValueChanged<AssistantMode> onAssistantModeChanged;

  /// Shows or hides the chat details panel; null when it doesn't fit.
  final VoidCallback? onToggleDetails;
  final VoidCallback? onOpenPreview;
  final bool detailsOpen;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final repo = ChatScope.of(context);
    final hasConversation = activeConversationId != null;
    return Container(
      height: hasConversation ? 48 : 52,
      decoration: hasConversation
          ? BoxDecoration(
              border: Border(bottom: BorderSide(color: luma.border)),
            )
          : null,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: _isTouch(context) ? 6 : 12),
        child: Row(
          children: [
            if (showSidebarButton)
              _IconAction(
                icon: const AssistantIcon(AssistantGlyph.panel),
                tooltip: t.assistantToggleSidebar,
                onTap: onToggleSidebar,
              ),
            if (showNewChatButton && activeConversationId != null)
              _IconAction(
                icon: const AssistantIcon(AssistantGlyph.compose),
                tooltip: t.assistantNewChat,
                onTap: () => onSelect(null),
              ),
            const SizedBox(width: 6),
            if (activeConversationId != null)
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: StreamBuilder<ChatConversationRecord?>(
                    key: ValueKey(activeConversationId),
                    stream: repo.watchConversation(activeConversationId!),
                    builder: (context, snap) {
                      final c = snap.data;
                      if (c == null) return const SizedBox.shrink();
                      return Builder(
                        builder: (anchorContext) => TextButton(
                          onPressed: () {
                            final box =
                                anchorContext.findRenderObject()! as RenderBox;
                            _showConversationMenu(
                              context,
                              box.localToGlobal(
                                box.size.bottomLeft(Offset.zero),
                              ),
                              c,
                              activeConversationId: activeConversationId,
                              onSelect: onSelect,
                            );
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: luma.textPrimary,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (c.archived) ...[
                                Tooltip(
                                  message: t.assistantArchivedChats,
                                  child: Icon(
                                    Icons.archive_outlined,
                                    size: 15,
                                    color: luma.textSecondary,
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ] else if (c.pinned) ...[
                                Icon(
                                  Icons.star_rounded,
                                  size: 15,
                                  color: luma.accent,
                                ),
                                const SizedBox(width: 6),
                              ],
                              Flexible(
                                child: Text(
                                  c.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 18,
                                color: luma.textMuted,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              )
            else if (showSidebarButton)
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AssistantModeSwitch(
                    mode: assistantMode,
                    onChanged: onAssistantModeChanged,
                  ),
                ),
              )
            else
              const Spacer(),
            if (onOpenPreview != null)
              _IconAction(
                icon: const Icon(Icons.preview_outlined),
                tooltip: t.commonPreview,
                onTap: onOpenPreview!,
              ),
            if (onToggleDetails != null)
              _IconAction(
                icon: const Icon(Icons.subject_rounded),
                tooltip: detailsOpen
                    ? t.assistantDetailsHide
                    : t.assistantDetailsShow,
                onTap: onToggleDetails!,
                selected: detailsOpen,
              ),
          ],
        ),
      ),
    );
  }
}

/// The greeting screen shown for a new chat: the moon and a time-of-day
/// greeting in serif, the composer in the middle of the page, and a row of
/// suggestion chips that prefill it. The whole group is centred on the
/// page, both ways.
class _HomeView extends StatelessWidget {
  const _HomeView({
    required this.syncService,
    required this.composer,
    required this.onSuggestion,
    required this.introductionEligibility,
    required this.controller,
    this.pinComposer = false,
  });

  final SyncService syncService;
  final Widget composer;
  final ValueChanged<String> onSuggestion;
  final Stream<bool> introductionEligibility;
  final ChatController controller;

  /// Phones keep the composer docked at the bottom, within thumb reach and
  /// right above the keyboard, with the greeting and chips above it.
  final bool pinComposer;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final name = _displayName(context, syncService);
    final memory = AssistantMemoryScope.maybeOf(context);
    final suggestions = [
      (
        Icons.extension_rounded,
        t.assistantSuggestPlugin,
        t.assistantSuggestPluginPrompt,
      ),
      (
        Icons.qr_code_2_rounded,
        t.assistantSuggestQr,
        t.assistantSuggestQrPrompt,
      ),
      (
        Icons.calendar_month_rounded,
        t.assistantSuggestWeek,
        t.assistantSuggestWeekPrompt,
      ),
      (
        Icons.sticky_note_2_rounded,
        t.assistantSuggestNote,
        t.assistantSuggestNotePrompt,
      ),
    ];
    Widget suggestionChips([Widget? introduction]) => Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        ?introduction,
        for (final (icon, label, prompt) in suggestions)
          _SuggestionChip(
            icon: icon,
            label: label,
            onTap: () => onSuggestion(prompt),
          ),
      ],
    );
    final chips =
        memory == null ||
            !memory.memoryEnabled ||
            memory.introductionCompleted ||
            controller.isSending
        ? suggestionChips()
        : StreamBuilder<bool>(
            stream: introductionEligibility,
            builder: (context, usage) => FutureBuilder<void>(
              future: memory.ready,
              builder: (context, ready) {
                if (usage.data != true ||
                    ready.connectionState != ConnectionState.done ||
                    !memory.memoryEnabled ||
                    memory.introductionCompleted) {
                  return suggestionChips();
                }
                return suggestionChips(
                  ActionChip(
                    avatar: Icon(
                      Icons.waving_hand_outlined,
                      size: 16,
                      color: luma.accent,
                    ),
                    label: Text(t.assistantIntroductionTitle),
                    backgroundColor: luma.accentSubtle,
                    side: BorderSide(color: luma.border),
                    onPressed: () {
                      final locale = Localizations.localeOf(context);
                      showDialog<void>(
                        context: context,
                        barrierDismissible: false,
                        builder: (_) => AssistantIntroductionDialog(
                          memory: memory,
                          loadQuestions: () =>
                              controller.loadIntroductionQuestions(
                                locale.toLanguageTag(),
                              ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          );

    final page = LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const ChatMoon(size: 40),
                      const SizedBox(width: 14),
                      Flexible(
                        child: AssistantGreeting(
                          name: name,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontFamily: chatSerifFamily,
                            fontFamilyFallback: chatSerifFallback,
                            fontSize: constraints.maxWidth < 500 ? 28 : 36,
                            fontWeight: FontWeight.w400,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (!pinComposer) ...[const SizedBox(height: 28), composer],
                  SizedBox(height: pinComposer ? 24 : 20),
                  chips,
                  if (pinComposer) const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!pinComposer) return page;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: page),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          child: composer,
        ),
      ],
    );
  }
}

/// The "Project" dropdown under the new-chat composer: picks which project
/// the chat is started in, or none. Projects are the only grouping luma
/// has, so there is no folder option here.
class _HomeProjectPicker extends StatelessWidget {
  const _HomeProjectPicker({required this.projectId, required this.onChanged});

  final int? projectId;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return StreamBuilder<List<ChatProjectRecord>>(
      stream: ChatScope.of(context).watchProjects(),
      builder: (context, snap) {
        final projects = snap.data ?? const <ChatProjectRecord>[];
        final current = projects.where((p) => p.id == projectId).firstOrNull;
        return MenuAnchor(
          alignmentOffset: const Offset(0, 4),
          style: MenuStyle(
            backgroundColor: WidgetStatePropertyAll(luma.surface),
            surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
            padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: luma.border),
              ),
            ),
          ),
          menuChildren: [
            MenuItemButton(
              leadingIcon: Icon(
                projectId == null
                    ? Icons.check_rounded
                    : Icons.chat_bubble_outline_rounded,
                size: 16,
              ),
              onPressed: () => onChanged(null),
              child: Text(t.assistantHomeNoProject),
            ),
            for (final project in projects)
              MenuItemButton(
                leadingIcon: Icon(
                  project.id == projectId
                      ? Icons.check_rounded
                      : Icons.folder_outlined,
                  size: 16,
                ),
                onPressed: () => onChanged(project.id),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 240),
                  child: Text(project.name, overflow: TextOverflow.ellipsis),
                ),
              ),
            if (projects.isEmpty)
              MenuItemButton(
                onPressed: null,
                child: Text(t.assistantCreateProjectFirst),
              ),
          ],
          builder: (context, controller, _) => TextButton(
            onPressed: () =>
                controller.isOpen ? controller.close() : controller.open(),
            style: TextButton.styleFrom(
              foregroundColor: current == null
                  ? luma.textSecondary
                  : luma.textPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  current == null
                      ? Icons.folder_open_outlined
                      : Icons.folder_rounded,
                  size: 16,
                  color: current == null ? luma.textSecondary : luma.accent,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    current?.name ?? t.assistantHomeProject,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 2),
                const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SuggestionChip extends StatefulWidget {
  const _SuggestionChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  State<_SuggestionChip> createState() => _SuggestionChipState();
}

class _SuggestionChipState extends State<_SuggestionChip> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: _hovering
                ? luma.surfaceHover
                : luma.surface.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: luma.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, size: 16, color: luma.textSecondary),
              const SizedBox(width: 8),
              Text(
                widget.label,
                style: TextStyle(
                  color: _hovering ? luma.textPrimary : luma.textSecondary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Actions for a conversation, from the sidebar's "…"
/// button, a right-click or long-press, or the title-bar dropdown.
/// [globalPosition] anchors the menu; null centres it in the overlay.
Future<void> _showConversationMenu(
  BuildContext context,
  Offset? globalPosition,
  ChatConversationRecord c, {
  required int? activeConversationId,
  required ValueChanged<int?> onSelect,
}) async {
  final luma = context.luma;
  final t = L.of(context);
  final repo = ChatScope.of(context);
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final anchor = globalPosition == null
      ? overlay.size.center(Offset.zero)
      : overlay.globalToLocal(globalPosition);
  final position = RelativeRect.fromRect(
    Rect.fromPoints(anchor, anchor),
    Offset.zero & overlay.size,
  );

  PopupMenuItem<String> item(
    String value,
    IconData icon,
    String label, {
    Color? color,
  }) => PopupMenuItem(
    value: value,
    height: 38,
    child: Row(
      children: [
        Icon(icon, size: 17, color: color ?? luma.textSecondary),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            label,
            style: TextStyle(color: color ?? luma.textPrimary, fontSize: 13.5),
          ),
        ),
      ],
    ),
  );

  final action = await showMenu<String>(
    context: context,
    position: position,
    color: luma.surface,
    constraints: const BoxConstraints(minWidth: 180),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: luma.border),
    ),
    items: [
      item(
        'pin',
        c.pinned ? Icons.star_rounded : Icons.star_outline_rounded,
        c.pinned ? t.assistantUnstar : t.assistantStar,
      ),
      item('rename', Icons.edit_outlined, t.assistantRename),
      item('project', Icons.drive_file_move_outlined, 'Move to project'),
      item(
        'archive',
        c.archived ? Icons.unarchive_outlined : Icons.archive_outlined,
        c.archived ? t.assistantRestoreChat : t.assistantArchiveChat,
      ),
      const PopupMenuDivider(),
      item('copyMarkdown', Icons.copy_rounded, t.assistantCopyChatMarkdown),
      item(
        'saveMarkdown',
        Icons.download_outlined,
        t.assistantSaveChatMarkdown,
      ),
      const PopupMenuDivider(),
      item(
        'delete',
        Icons.delete_outline_rounded,
        t.assistantDelete,
        color: luma.danger,
      ),
    ],
  );

  if (!context.mounted) return;
  switch (action) {
    case 'project':
      final projects = await repo.watchProjects().first;
      if (!context.mounted) return;
      final selected = await showDialog<int>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(L.of(context).assistantMoveChat),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, -1),
              child: Text(L.of(context).assistantMainChats),
            ),
            for (final project in projects)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, project.id),
                child: Text(project.name),
              ),
            if (projects.isEmpty)
              Padding(
                padding: EdgeInsets.all(20),
                child: Text(L.of(context).assistantCreateProjectFirst),
              ),
          ],
        ),
      );
      if (selected != null) {
        await repo.moveConversation(c.id, selected == -1 ? null : selected);
        if (c.id == activeConversationId) onSelect(c.id);
      }
    case 'rename':
      _renameConversation(context, c);
    case 'pin':
      repo.setPinned(c.id, !c.pinned);
    case 'archive':
      final String status;
      try {
        await repo.setArchived(c.id, !c.archived);
        status = c.archived ? t.assistantChatRestored : t.assistantChatArchived;
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(t.assistantHistoryActionFailed)),
          );
        }
        return;
      }
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(status)));
      }
    case 'copyMarkdown':
    case 'saveMarkdown':
      await _exportConversationMarkdown(
        context,
        repo,
        c,
        copy: action == 'copyMarkdown',
      );
    case 'delete':
      _confirmDelete(
        context,
        c,
        activeConversationId: activeConversationId,
        onSelect: onSelect,
      );
  }
}

Future<void> _exportConversationMarkdown(
  BuildContext context,
  ChatRepository repo,
  ChatConversationRecord conversation, {
  required bool copy,
}) async {
  final t = L.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final String status;
  try {
    final messages = await repo.loadMessages(conversation.id);
    if (!context.mounted) return;
    final transcript = StringBuffer();
    for (final message in messages) {
      final speaker = switch (message.role) {
        'user' => t.assistantArtifactsYou,
        'assistant' => t.navAssistant,
        _ => null,
      };
      final text = message.content.trimRight();
      if (speaker == null || text.isEmpty) continue;
      transcript
        ..writeln('## $speaker')
        ..writeln()
        ..writeln(text)
        ..writeln();
    }
    if (transcript.isEmpty) {
      status = t.assistantChatMarkdownEmpty;
    } else {
      final title = conversation.title
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim()
          .replaceAllMapped(
            RegExp(r'[\\\x60*_[\]<>#]'),
            (match) => '\\${match[0]}',
          );
      final heading = title.isEmpty ? t.assistantNewConversation : title;
      final markdown = '# $heading\n\n$transcript';
      if (copy) {
        await Clipboard.setData(ClipboardData(text: markdown));
        status = t.assistantChatMarkdownCopied;
      } else {
        final mobile = Platform.isAndroid || Platform.isIOS;
        final bytes = utf8.encode(markdown);
        final path = await FilePicker.saveFile(
          dialogTitle: t.assistantSaveChatMarkdown,
          fileName: 'luma-chat-${conversation.id}.md',
          type: FileType.custom,
          allowedExtensions: const ['md'],
          bytes: mobile ? bytes : null,
        );
        if (path == null) return;
        if (!mobile) await File(path).writeAsBytes(bytes, flush: true);
        status = t.assistantChatMarkdownSaved;
      }
    }
  } catch (_) {
    if (context.mounted && messenger.mounted) {
      messenger.showSnackBar(
        SnackBar(content: Text(t.assistantChatMarkdownFailed)),
      );
    }
    return;
  }
  if (context.mounted && messenger.mounted) {
    messenger.showSnackBar(SnackBar(content: Text(status)));
  }
}

void _renameConversation(BuildContext context, ChatConversationRecord c) {
  final luma = context.luma;
  final t = L.of(context);
  final repo = ChatScope.of(context);
  final controller = TextEditingController(text: c.title);
  showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: luma.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: luma.border),
      ),
      title: Text(
        t.assistantRenameTitle,
        style: TextStyle(color: luma.textPrimary),
      ),
      content: TextField(
        controller: controller,
        autofocus: true,
        style: TextStyle(color: luma.textPrimary),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: luma.background,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: luma.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: luma.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: luma.accent),
          ),
        ),
        onSubmitted: (value) {
          final trimmed = value.trim();
          if (trimmed.isNotEmpty) repo.renameConversation(c.id, trimmed);
          Navigator.of(dialogContext).pop();
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(
            t.commonCancel,
            style: TextStyle(color: luma.textSecondary),
          ),
        ),
        TextButton(
          onPressed: () {
            final trimmed = controller.text.trim();
            if (trimmed.isNotEmpty) repo.renameConversation(c.id, trimmed);
            Navigator.of(dialogContext).pop();
          },
          child: Text(t.commonSave, style: TextStyle(color: luma.accent)),
        ),
      ],
    ),
  );
}

void _confirmDelete(
  BuildContext context,
  ChatConversationRecord c, {
  required int? activeConversationId,
  required ValueChanged<int?> onSelect,
}) {
  final luma = context.luma;
  final t = L.of(context);
  final repo = ChatScope.of(context);
  showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: luma.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: luma.border),
      ),
      title: Text(
        t.assistantDeleteTitle(c.title),
        style: TextStyle(color: luma.textPrimary),
      ),
      content: Text(
        t.assistantDeleteBody,
        style: TextStyle(color: luma.textSecondary),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(
            t.commonCancel,
            style: TextStyle(color: luma.textSecondary),
          ),
        ),
        TextButton(
          onPressed: () {
            repo.deleteConversation(c.id);
            if (c.id == activeConversationId) onSelect(null);
            Navigator.of(dialogContext).pop();
          },
          child: Text(t.commonDelete, style: TextStyle(color: luma.danger)),
        ),
      ],
    ),
  );
}

class _ConversationThread extends StatelessWidget {
  const _ConversationThread({
    super.key,
    required this.conversationId,
    required this.thinking,
    required this.draft,
    required this.activity,
    required this.turnActivity,
    required this.composer,
    required this.onOpenPlugin,
    required this.onBranch,
    required this.onEdit,
  });

  final int conversationId;
  final bool thinking;
  final ValueListenable<String> draft;
  final ValueListenable<AssistantActivity?> activity;
  final ValueListenable<List<ChatTurnActivity>> turnActivity;
  final Widget composer;
  final ValueChanged<String> onOpenPlugin;
  final ValueChanged<ChatMessageRecord>? onBranch;
  final ValueChanged<ChatMessageRecord>? onEdit;

  @override
  Widget build(BuildContext context) {
    final repo = ChatScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ChatMessageList(
            stream: repo.watchMessages(conversationId),
            thinking: thinking,
            draft: draft,
            activity: activity,
            turnActivity: turnActivity,
            onOpenQrPlugin: () => onOpenPlugin('qr-code-generator'),
            onBranch: onBranch,
            onEdit: onEdit,
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final inset = chatColumnInset(constraints.maxWidth);
            return Padding(
              padding: EdgeInsets.fromLTRB(inset, 0, inset, 8),
              child: composer,
            );
          },
        ),
      ],
    );
  }
}

/// Connects the composer to provider controls, attachments and usage limits.
class _ChatComposer extends StatefulWidget {
  const _ChatComposer({
    required this.conversationId,
    required this.controller,
    required this.keyStore,
    required this.syncService,
    required this.settings,
    required this.onSend,
    required this.onOpenPlugin,
    required this.composeMode,
    required this.onComposeModeChanged,
    required this.artifactType,
    required this.onArtifactTypeChanged,
    required this.attachments,
    required this.onRemoveAttachment,
    required this.onUpload,
    this.onPaste,
    this.textController,
    this.initialText,
    this.focusNode,
    this.hintText,
    this.minLines = 1,
    this.autofocus = false,
    this.homeLayout = false,
    this.projectPicker,
  });

  /// The new-chat screen's roomier layout: + and send inside the field, the
  /// project picker and model controls underneath.
  final bool homeLayout;

  /// Shown under the field in [homeLayout].
  final Widget? projectPicker;

  /// Null on the greeting screen, before the chat exists.
  final int? conversationId;
  final ChatController controller;
  final AiKeyStore keyStore;
  final SyncService syncService;
  final SettingsController settings;
  final ValueChanged<String> onSend;
  final ValueChanged<String> onOpenPlugin;
  final AssistantComposeMode composeMode;
  final ValueChanged<AssistantComposeMode> onComposeModeChanged;
  final String? artifactType;
  final ValueChanged<String?> onArtifactTypeChanged;
  final List<AssistantAttachment> attachments;
  final ValueChanged<AssistantAttachment> onRemoveAttachment;
  final VoidCallback onUpload;
  final VoidCallback? onPaste;
  final TextEditingController? textController;
  final String? initialText;
  final FocusNode? focusNode;
  final String? hintText;
  final int minLines;
  final bool autofocus;

  @override
  State<_ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends State<_ChatComposer> {
  static const _aiUsagePluginId = 'ai-usage';

  List<ChatUsageLimit> _limits = const [];
  String? _limitsNote;
  bool _blocked = false;
  bool _wasSending = false;
  bool _usagePluginInstalled = false;
  Stream<List<ChatMessageRecord>>? _messages;
  StreamSubscription<List<InstalledPluginRecord>>? _installedSub;

  late final _voice = ServerVoiceInput(widget.syncService)
    ..addListener(_onVoiceChanged);

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    widget.settings.addListener(_refreshUsage);
    LocalModelStore.instance.addListener(_refreshUsage);
  }

  void _onVoiceChanged() => setState(() {});

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _refreshUsage();
    _messages ??= _watchMessages();
    _installedSub ??= PluginScope.of(context).watchInstalled().listen((all) {
      final installed = all.any((p) => p.pluginId == _aiUsagePluginId);
      if (installed != _usagePluginInstalled && mounted) {
        setState(() => _usagePluginInstalled = installed);
      }
    });
  }

  @override
  void didUpdateWidget(_ChatComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversationId != widget.conversationId) {
      _messages = _watchMessages();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    widget.settings.removeListener(_refreshUsage);
    LocalModelStore.instance.removeListener(_refreshUsage);
    _installedSub?.cancel();
    _voice.dispose();
    super.dispose();
  }

  Stream<List<ChatMessageRecord>>? _watchMessages() {
    final id = widget.conversationId;
    return id == null ? null : ChatScope.of(context).watchMessages(id);
  }

  void _onControllerChanged() {
    // Refresh the limits when a send finishes (isSending true→false).
    final sending = widget.controller.isSending;
    if (_wasSending && !sending) _refreshUsage();
    _wasSending = sending;
  }

  Future<void> _refreshUsage() async {
    final t = L.of(context);
    final settings = widget.settings;
    final providerId = settings.aiProviderId;
    List<ChatUsageLimit> limits = const [];
    String? note;
    bool blocked;

    if (providerId == AiProviderId.local.name) {
      blocked = !await LocalModelStore.instance.isInstalled;
      note = t.assistantNoLimits;
    } else if (providerId == AiProviderId.google.name &&
        await widget.keyStore.readKey(providerId) == null) {
      final status = await widget.syncService.aiStatus();
      if (status == null) {
        note = t.assistantUsageUnavailable;
        blocked = false;
      } else if (status.promoFor(settings.aiMode) case final promo?) {
        final usedPct = (promo.usedFraction * 100).round();
        limits = [
          ChatUsageLimit(
            label: promo.name,
            detail: '$usedPct%',
            fraction: promo.usedFraction,
          ),
        ];
        blocked = promo.tokensRemaining <= 0;
      } else {
        final modeUsage = status.usageFor(settings.aiMode);
        limits = [
          ChatUsageLimit(
            label: t.assistantFiveHourLimit,
            detail: '${modeUsage.fiveHourPct}%',
            fraction: modeUsage.fiveHourPct / 100,
          ),
          ChatUsageLimit(
            label: t.assistantWeeklyLimit,
            detail: '${modeUsage.weeklyPct}%',
            fraction: modeUsage.weeklyPct / 100,
          ),
        ];
        blocked = modeUsage.fiveHourPct >= 100 || modeUsage.weeklyPct >= 100;
      }
    } else {
      note = t.assistantUsageUnlimited;
      blocked = false;
    }

    if (!mounted) return;
    setState(() {
      _limits = limits;
      _limitsNote = note;
      _blocked = blocked;
    });
  }

  Future<ComposeModeAvailability> _composeModeAvailability() async {
    final settings = widget.settings;
    final status = await widget.syncService.aiStatus();
    return ComposeModeAvailability(
      research: deepResearchAvailable(settings.aiProviderId, settings.aiMode),
      picture: status?.pictureConfigured ?? false,
      picturePercent: status?.pictureWeeklyPct,
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    final t = L.of(context);
    final providerId = settings.aiProviderId;
    final meter = StreamBuilder<List<ChatMessageRecord>>(
      stream: _messages,
      builder: (context, snap) => ChatUsageMeter(
        contextWindow: contextWindowFor(providerId),
        lastReply: snap.data == null ? null : ChatReplyUsage.latest(snap.data!),
        limits: _limits,
        limitsTitle:
            '${t.assistantUsageLimits} · ${aiProviderById(providerId).displayName}',
        limitsNote: _limitsNote,
        onOpenBreakdown: _usagePluginInstalled
            ? () => widget.onOpenPlugin(_aiUsagePluginId)
            : null,
      ),
    );
    final composeMode = widget.composeMode;
    final filesAllowed = assistantFilesAllowed(settings.selectedPlanId);
    final artifactType = widget.artifactType;
    return ChatInputBar(
      voiceInput: _voice.input,
      onStartTyping: widget.controller.warmUpLocalModel,
      onPaste: widget.controller.isSending ? null : widget.onPaste,
      sending: widget.controller.isSending,
      enabled: !_blocked,
      caption: '',
      toolbarInside: widget.homeLayout,
      belowLeading: widget.projectPicker,
      leading: ComposeModeButton(
        mode: composeMode,
        onChanged: widget.onComposeModeChanged,
        availability: _composeModeAvailability,
        modesAllowed: composeModesUnlocked(settings.selectedPlanId),
        filesAllowed: filesAllowed,
        artifactType: artifactType,
        onArtifactTypeChanged: widget.onArtifactTypeChanged,
        onUpload: widget.onUpload,
        showSelectionPills: false,
      ),
      modeActions:
          composeMode == AssistantComposeMode.chat && artifactType == null
          ? null
          : ComposeModeSelections(
              mode: composeMode,
              artifactType: artifactType,
              onClearMode: () =>
                  widget.onComposeModeChanged(AssistantComposeMode.chat),
              onClearArtifact: () => widget.onArtifactTypeChanged(null),
            ),
      footerLeading: filesAllowed && !widget.homeLayout
          ? IconButton(
              tooltip: t.assistantUploadFiles,
              onPressed: widget.controller.isSending ? null : widget.onUpload,
              icon: const Icon(Icons.attach_file_rounded, size: 18),
              style: IconButton.styleFrom(
                foregroundColor: context.luma.textSecondary,
                minimumSize: const Size.square(32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: EdgeInsets.zero,
              ),
            )
          : null,
      hasAttachments: widget.attachments.isNotEmpty,
      attachments: widget.attachments.isEmpty
          ? null
          : Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final attachment in widget.attachments)
                  InputChip(
                    label: Text(
                      attachment.name,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onDeleted: () => widget.onRemoveAttachment(attachment),
                    avatar: Icon(
                      attachment.isImage
                          ? Icons.image_outlined
                          : attachment.isLocalFile
                          ? Icons.swap_horiz_rounded
                          : Icons.description_outlined,
                      size: 16,
                    ),
                  ),
              ],
            ),
      modelSelector: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: AssistantModelSelector(
              settings: settings,
              keyStore: widget.keyStore,
              picture: composeMode == AssistantComposeMode.picture,
            ),
          ),
          if (composeMode != AssistantComposeMode.picture)
            Flexible(child: AssistantEffortButton(settings: settings)),
          meter,
        ],
      ),
      controller: widget.textController,
      initialText: widget.initialText,
      focusNode: widget.focusNode,
      hintText: switch (composeMode) {
        AssistantComposeMode.plan => t.assistantPlanComposerHint,
        AssistantComposeMode.deepResearch => t.assistantResearchComposerHint,
        AssistantComposeMode.picture => t.assistantPictureComposerHint,
        AssistantComposeMode.chat =>
          widget.artifactType == null
              ? widget.hintText
              : 'Describe the .${widget.artifactType} file you want to create…',
      },
      minLines: widget.minLines,
      autofocus: widget.autofocus,
      onSend: widget.onSend,
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.error});
  final Object error;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: LumaEmptyState(
          icon: Icons.error_outline_rounded,
          title: L.of(context).assistantWouldntWakeUp,
          subtitle: '$error',
        ),
      ),
    );
  }
}

class _NoKeyState extends StatelessWidget {
  const _NoKeyState({
    required this.settings,
    required this.keyStore,
    required this.localModel,
    required this.onOpenSettings,
    required this.onRecheck,
  });

  final SettingsController settings;
  final AiKeyStore keyStore;
  final bool localModel;
  final VoidCallback onOpenSettings;
  final VoidCallback onRecheck;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    if (localModel) {
      final store = LocalModelStore.instance;
      return Center(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) => LumaEmptyState(
            icon: Icons.smart_toy_rounded,
            title: t.assistantDownloadTitle,
            subtitle: !LocalModelStore.supported
                ? t.assistantDownloadUnsupported
                : store.isDownloading
                ? t.assistantDownloadingModel(
                    LocalModelStore.modelDisplayName,
                    LocalModelStore.modelSizeLabel,
                  )
                : t.assistantDownloadPrompt(
                    LocalModelStore.modelDisplayName,
                    LocalModelStore.modelSizeLabel,
                  ),
            action: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!LocalModelStore.supported) ...[
                  Text(t.assistantChooseAnotherModel),
                ] else if (store.isDownloading) ...[
                  SizedBox(
                    width: 280,
                    child: LinearProgressIndicator(value: store.progress),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    store.progress == null
                        ? t.assistantDownloadingModelShort
                        : '${(store.progress! * 100).toStringAsFixed(0)}%',
                  ),
                ] else
                  LumaPrimaryButton(
                    label: t.assistantDownloadModel,
                    icon: Icons.download_rounded,
                    onTap: () async {
                      await store.download();
                      onRecheck();
                    },
                  ),
                if (store.error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    t.assistantDownloadFailed('${store.error}'),
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: 12),
                AssistantModelSelector(settings: settings, keyStore: keyStore),
              ],
            ),
          ),
        ),
      );
    }
    return Center(
      child: LumaEmptyState(
        icon: Icons.smart_toy_rounded,
        title: t.assistantModelUnavailableTitle,
        subtitle: t.assistantModelUnavailableBody,
        action: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                LumaPrimaryButton(
                  label: t.assistantOpenSettings,
                  icon: Icons.settings_rounded,
                  onTap: onOpenSettings,
                ),
                const SizedBox(width: 10),
                LumaGhostButton(
                  label: t.assistantIAddedKey,
                  icon: Icons.refresh_rounded,
                  onTap: onRecheck,
                ),
              ],
            ),
            const SizedBox(height: 12),
            AssistantModelSelector(settings: settings, keyStore: keyStore),
          ],
        ),
      ),
    );
  }
}
