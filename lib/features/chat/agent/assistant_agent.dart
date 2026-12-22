import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../../../l10n/current_l.dart';
import '../../../settings/settings_controller.dart';
import '../../plugins/installed/calendar/calendar_repository.dart';
import '../ai_key_store.dart';
import '../assistant_files.dart';
import '../chat_controller.dart';
import '../chat_turn_activity.dart';
import '../companion/companion.dart';
import '../data/chat_repository.dart';
import '../live/live_agenda.dart';
import '../live/live_moon.dart';
import '../live/live_talk.dart';
import '../live/reply_speaker.dart';
import '../providers/ai_client.dart';
import '../voice/voice_input.dart';
import 'agent_config.dart';
import 'agent_prompts.dart';
import 'connections/calendar_connections.dart';
import 'connections/luma_library.dart';
import 'screen_reader.dart';

/// Why the agent isn't looking at the screen although it was asked to.
enum AgentPause { none, snoozed, hiddenWindow, dailyLimit, problem }

/// luma as an always-on agent: it belongs to the app rather than to the
/// Assistant page, so it keeps its conversation, its tasks and the screen
/// going while the window is closed to the tray.
///
/// By itself it only looks things up and says something about it. Anything
/// that changes something happens in an ordinary chat turn the user starts.
class AssistantAgent extends ChangeNotifier {
  AssistantAgent({
    required this.chats,
    required this.settings,
    required ChatController Function(AiKeyStore? keys) createController,
    Future<AiKeyStore?> Function()? loadKeys,
    AgentStore? store,
    this.screen,
    ReplySpeaker? speaker,
    this.voice,
    Stream<List<EventRecord>> Function()? events,
    this.calendars,
    this.companion,
    this.language = _english,
    this.clock = DateTime.now,
  }) : _createController = createController,
       _loadKeys = loadKeys ?? AiKeyStore.load,
       _ownEvents = events,
       _store = store ?? AgentStore(),
       speaker = speaker ?? ReplySpeaker() {
    talk = LiveTalk(
      onText: (text) => ask(text, look: watching, aloud: true),
      clock: clock,
    )..addListener(notifyListeners);
    this.speaker.speaking.addListener(notifyListeners);
    calendars?.addListener(notifyListeners);
    companion?.addListener(notifyListeners);
  }

  static String _english() => 'en';

  final ChatRepository chats;
  final SettingsController settings;
  final ChatController Function(AiKeyStore? keys) _createController;
  final Future<AiKeyStore?> Function() _loadKeys;
  final AgentStore _store;

  /// Null where luma can't see the screen.
  final ScreenReader? screen;
  final ReplySpeaker speaker;

  /// The microphone, when the server has voice typing switched on.
  final VoiceInput? Function()? voice;
  final Stream<List<EventRecord>> Function()? _ownEvents;

  /// Google and Outlook calendars, when this app can connect them.
  final CalendarConnections? calendars;

  /// The side of luma that asks the user things. Owned by the agent.
  final Companion? companion;

  /// The language replies are read and background updates written in, as a
  /// code such as `nl`.
  final String Function() language;
  final DateTime Function() clock;
  late final LiveTalk talk;

  static const tickEvery = Duration(seconds: 20);

  /// After this long without a word the next question starts a new chat.
  static const _conversationRest = Duration(hours: 8);

  /// Nobody is at the computer after this long.
  static const _away = Duration(minutes: 3);

  /// Below this two pictures of the screen count as the same.
  static const _sameScreen = 3.0;

  // ---- Settings -------------------------------------------------------------

  AgentConfig get config => _config;
  AgentConfig _config = const AgentConfig();
  bool _loaded = false;
  bool _allowed = true;
  bool _disposed = false;
  Timer? _timer;
  StreamSubscription<List<EventRecord>>? _eventsSub;
  List<EventRecord> _events = const [];

  bool get running => _loaded && _allowed && _config.enabled;
  bool get watching =>
      running && _config.watchExplained && _config.watching && screen != null;

  Future<void> init() async {
    final config = await _store.load();
    if (_disposed) return;
    _config = config;
    _loaded = true;
    _applyRunning();
    notifyListeners();
    await companion?.init();
  }

  /// Off while "No AI" is on, whatever the agent's own switch says.
  set allowed(bool value) {
    if (value == _allowed) return;
    _allowed = value;
    _applyRunning();
    // Set while the shell is building.
    scheduleMicrotask(() {
      if (!_disposed) notifyListeners();
    });
  }

  void _save(AgentConfig config) {
    _config = config;
    unawaited(_store.save(config));
    if (!_disposed) notifyListeners();
  }

  void _applyRunning() {
    if (!running) {
      _timer?.cancel();
      _timer = null;
      unawaited(_eventsSub?.cancel());
      _eventsSub = null;
      talk.cancel();
      _forgetScreen();
      return;
    }
    _timer ??= Timer.periodic(tickEvery, (_) => unawaited(tick()));
    unawaited(calendars?.refresh());
    _eventsSub ??= watchEvents()?.listen(
      (events) => _events = events,
      onError: (_) {},
    );
  }

  /// Everything on the user's calendars: luma's own and the connected ones.
  Stream<List<EventRecord>>? watchEvents() {
    final own = _ownEvents;
    if (own == null) return null;
    return Stream.multi((listener) {
      List<EventRecord>? mine;
      void send() {
        if (mine case final events?) {
          listener.add([...events, ...?calendars?.events]);
        }
      }

      calendars?.addListener(send);
      final sub = own().listen((events) {
        mine = events;
        send();
      }, onError: listener.addError);
      listener.onCancel = () {
        calendars?.removeListener(send);
        return sub.cancel();
      };
    });
  }

  void setReadsMail(bool on) => _save(_config.copyWith(readsMail: on));

  void setSourceHidden(LumaSource source, bool hidden) => _save(
    _config.copyWith(
      hiddenSources: hidden
          ? {..._config.hiddenSources, source}
          : ({..._config.hiddenSources}..remove(source)),
    ),
  );

  void setEnabled(bool on) {
    _save(_config.copyWith(enabled: on));
    _applyRunning();
  }

  /// The island carries the sign that luma is looking, so it can't be put
  /// away while it does.
  void setIsland(bool on) {
    _save(_config.copyWith(island: on, watching: on && _config.watching));
    if (!on) _forgetScreen();
  }

  /// Switches watching on or off. Does nothing until [explainWatching] was
  /// called: the user first has to know what leaves the computer.
  void setWatching(bool on) {
    if (on && !_config.watchExplained) return;
    _snoozedUntil = null;
    _problem = null;
    _quietUntil = null;
    if (!on) _forgetScreen();
    _save(_config.copyWith(watching: on, island: on ? true : _config.island));
  }

  void explainWatching() => _save(_config.copyWith(watchExplained: true));

  void setWholeScreen(bool on) {
    _lastShot = null;
    _save(_config.copyWith(wholeScreen: on));
  }

  void setLookEvery(int minutes) =>
      _save(_config.copyWith(lookEveryMinutes: minutes));

  void setChecksPerDay(int checks) =>
      _save(_config.copyWith(checksPerDay: checks));

  void setCalendarAlerts(bool on) =>
      _save(_config.copyWith(calendarAlerts: on));

  void setHiddenWords(List<String> words) => _save(
    _config.copyWith(
      hiddenWords: {
        for (final word in words)
          if (word.trim().isNotEmpty) word.trim(),
      }.toList(),
    ),
  );

  void setIslandX(double x) =>
      _save(_config.copyWith(islandX: x.clamp(0.0, 1.0)));

  void addTask(String prompt, int everyMinutes) {
    final text = prompt.trim();
    if (text.isEmpty || _config.tasks.length >= AgentConfig.maxTasks) return;
    _save(
      _config.copyWith(
        tasks: [
          ..._config.tasks,
          AgentTask(id: _newId(), prompt: text, everyMinutes: everyMinutes),
        ],
      ),
    );
  }

  void removeTask(String id) => _save(
    _config.copyWith(
      tasks: [
        for (final task in _config.tasks)
          if (task.id != id) task,
      ],
    ),
  );

  void setTaskActive(String id, bool active) =>
      _editTask(id, (task) => task.copyWith(active: active));

  void _editTask(String id, AgentTask Function(AgentTask) edit) => _save(
    _config.copyWith(
      tasks: [
        for (final task in _config.tasks) task.id == id ? edit(task) : task,
      ],
    ),
  );

  void clearUpdates() {
    _notice = null;
    _save(_config.copyWith(updates: const []));
  }

  int _ids = 0;
  String _newId() => '${clock().microsecondsSinceEpoch}-${_ids++}';

  // ---- The conversation -----------------------------------------------------

  ChatController? _controller;

  /// The controller every Assistant screen shares with the agent.
  ChatController controllerWith(AiKeyStore? keys) {
    final existing = _controller;
    if (existing != null) return existing;
    final controller = _createController(keys);
    controller.addListener(_onControllerChanged);
    return _controller = controller;
  }

  Future<ChatController> _ready() async =>
      _controller ?? controllerWith(await _loadKeys());

  bool _wasSending = false;
  void _onControllerChanged() {
    if (_controller!.isSending == _wasSending) return;
    _wasSending = _controller!.isSending;
    if (!_disposed) notifyListeners();
  }

  int? get conversationId => _conversationId;
  int? _conversationId;
  DateTime? _lastAsked;
  Stream<List<ChatMessageRecord>>? _messages;

  /// The messages of the agent's conversation, or null before the first.
  Stream<List<ChatMessageRecord>>? get messages => _messages;

  void openConversation(int? id) {
    if (id == _conversationId) return;
    _conversationId = id;
    _lastAsked = id == null ? null : clock();
    _messages = id == null ? null : chats.watchMessages(id);
    _question = null;
    _reply = null;
    _askProblem = null;
    notifyListeners();
  }

  /// Puts a conversation nobody has added to for hours away, so the
  /// Assistant tab opens fresh, with something new to ask.
  void restConversation() {
    if (_conversationId == null || busy || !_rested) return;
    openConversation(null);
  }

  /// While the Assistant tab exists: a question may have come due.
  void onMinute() {
    restConversation();
    if (_conversationId == null && !_disposed) notifyListeners();
  }

  bool get _rested =>
      _lastAsked != null && clock().difference(_lastAsked!) > _conversationRest;

  /// What luma would like to ask, where the Assistant tab shows it: before a
  /// conversation starts, or during one when a check-in was announced.
  CompanionOpener? get opener {
    if (!_allowed || _answering) return null;
    final opener = companion?.opener;
    if (opener == null || _conversationId == null) return opener;
    return opener.checkIn != null && _notice?.kind == AgentUpdateKind.checkIn
        ? opener
        : null;
  }

  bool get thinking => _answering;
  bool _answering = false;

  /// Whether luma is answering anywhere, in this conversation or another.
  bool get busy => _answering || (_controller?.isSending ?? false);

  /// Whether the agent reads the current reply aloud itself, because it was
  /// asked out loud on the island.
  bool get readsReply => _readsReply;
  bool _readsReply = false;

  /// The last exchange on the island.
  String? get question => _question;
  String? _question;
  String? get reply => _reply;
  String? _reply;
  bool get replyFailed => _replyFailed;
  bool _replyFailed = false;

  /// Why the last question never made it into the conversation.
  String? get askProblem => _askProblem;
  String? _askProblem;

  String get draft => _answering ? _controller?.draftReply.value ?? '' : '';
  ValueNotifier<String>? get draftReply => _controller?.draftReply;

  LiveMood get mood => switch (talk.mic) {
    LiveMic.recording => LiveMood.listening,
    LiveMic.transcribing => LiveMood.thinking,
    _ when _answering => LiveMood.thinking,
    _ when speaker.speaking.value => LiveMood.speaking,
    _ => LiveMood.idle,
  };

  /// Asks [text] in the agent's own conversation. With [look] the window
  /// the user was in goes along, for this one question. [answering] is the
  /// question of luma's that was on screen; it goes in first, so the answer
  /// means something.
  Future<void> ask(
    String text, {
    bool look = false,
    bool aloud = false,
    CompanionOpener? answering,
  }) async {
    final prompt = text.trim();
    if (prompt.isEmpty || busy) return;
    speaker.stop();
    talk.clearProblem();
    _answering = true;
    _readsReply = aloud;
    _question = prompt;
    _reply = null;
    _replyFailed = false;
    _askProblem = null;
    notifyListeners();
    try {
      final controller = await _ready();
      AssistantAttachment? shot;
      if (look) {
        final (seen, problem) = await _lookNow();
        if (seen == null) {
          _fail(problem!);
          return;
        }
        shot = AssistantAttachment(
          name: 'screen.jpg',
          mimeType: 'image/jpeg',
          base64Data: base64Encode(seen.jpeg),
        );
      }
      final id = await _conversationFor(prompt, answering);
      await controller.sendMessage(id, prompt, screenshot: shot);
      if (_disposed || id != _conversationId) return;
      final last = (await chats.loadMessages(id)).lastOrNull;
      if (last == null || last.role == 'user') return;
      _reply = last.content;
      _replyFailed = last.role == 'error';
      if (aloud && !_replyFailed && settings.assistantSpeaks) {
        speaker.speak(spokenText(last.content), language: language());
      }
    } catch (error) {
      _fail(
        error is PrivateChatUnavailable
            ? '$error'
            : currentL.commonErrorDetail('$error'),
      );
    } finally {
      _answering = false;
      if (!_disposed) notifyListeners();
    }
  }

  void _fail(String message) {
    _reply = message;
    _askProblem = message;
    _replyFailed = true;
  }

  /// The conversation the next question belongs in. An update the user is
  /// answering goes in first, so "yes, do that" means something.
  Future<int> _conversationFor(String prompt, CompanionOpener? opener) async {
    final now = clock();
    final current = _conversationId;
    final stale =
        current == null ||
        _rested ||
        await chats.loadConversation(current) == null;
    final waiting = _notice;
    // A check-in's announcement says nothing worth answering; its question
    // is the opener.
    final notice = waiting?.kind == AgentUpdateKind.checkIn ? null : waiting;
    final int id;
    if (stale) {
      id = await chats.createConversation(
        title: notice == null && opener == null
            ? null
            : clipAgentText(prompt, 40),
        private: true,
      );
      _conversationId = id;
      _messages = chats.watchMessages(id);
    } else {
      id = current;
    }
    _lastAsked = now;
    _notice = null;
    if (opener != null) {
      await chats.addMessage(id, 'assistant', opener.text(currentL));
      companion?.answered(opener);
    }
    if (notice != null) {
      await chats.addMessage(
        id,
        'assistant',
        [?notice.title, notice.text].join('\n\n'),
      );
    }
    notifyListeners();
    return id;
  }

  void startOver() {
    speaker.stop();
    openConversation(null);
  }

  /// Taps on the microphone: start, finish, or stop reading aloud.
  void toggleTalk() {
    if (speaker.speaking.value) {
      speaker.stop();
    } else if (talk.mic == LiveMic.recording) {
      unawaited(talk.finish());
    } else if (talk.mic == LiveMic.off && !busy) {
      final input = voice?.call();
      if (input != null) unawaited(talk.start(input));
    }
  }

  bool get canTalk => voice?.call() != null;

  /// Deletes every conversation of the Assistant tab, and what luma still
  /// wanted to ask because of them. What it remembers stays in Memory.
  Future<void> deleteConversations() async {
    if (busy) return;
    openConversation(null);
    await chats.deletePrivateConversations();
    companion?.forget();
  }

  // ---- Updates --------------------------------------------------------------

  /// The newest update nobody has waved away or answered yet.
  AgentUpdate? get notice => _notice;
  AgentUpdate? _notice;

  void dismissNotice() {
    if (_notice == null) return;
    _notice = null;
    notifyListeners();
  }

  /// Says that luma has a question, not which: the island is on screen for
  /// anyone to read, and updates are kept in the clear.
  void _announceCheckIn() {
    if (busy || (_snoozedUntil?.isAfter(clock()) ?? false)) return;
    if (!(companion?.takeAnnouncement() ?? false)) return;
    _notice = AgentUpdate(
      id: _newId(),
      kind: AgentUpdateKind.checkIn,
      text: currentL.companionWaiting,
      at: clock(),
    );
    notifyListeners();
  }

  void _tell(AgentUpdateKind kind, String text, {String? title}) {
    final update = AgentUpdate(
      id: _newId(),
      kind: kind,
      text: text,
      at: clock(),
      title: title,
    );
    _notice = update;
    _save(
      _config.copyWith(
        updates: [
          update,
          ..._config.updates,
        ].take(AgentConfig.maxUpdates).toList(),
      ),
    );
  }

  // ---- Working by itself ----------------------------------------------------

  bool _working = false;
  DateTime? _quietUntil;

  /// What went wrong with the last background check, until one works.
  String? get problem => _problem;
  String? _problem;

  DateTime? _snoozedUntil;
  DateTime? _lastLook;
  ScreenShot? _lastShot;
  String? _lastTitle;
  bool _behindHidden = false;

  /// The program luma last looked at, for the status line.
  String? get lookedAt => _lookedAt;
  String? _lookedAt;

  /// Questions about what was on screen at the last look.
  List<String> get suggestions => _suggestions;
  List<String> _suggestions = const [];

  void snooze(Duration time) {
    _forgetScreen();
    _snoozedUntil = clock().add(time);
    notifyListeners();
  }

  void wake() {
    _snoozedUntil = null;
    notifyListeners();
  }

  AgentPause get pause {
    if (!watching) return AgentPause.none;
    if (_snoozedUntil?.isAfter(clock()) ?? false) return AgentPause.snoozed;
    if (_spentToday) return AgentPause.dailyLimit;
    if (_problem != null) return AgentPause.problem;
    if (_behindHidden) return AgentPause.hiddenWindow;
    return AgentPause.none;
  }

  int get checksToday =>
      _config.usageDay == _day(clock()) ? _config.usageToday : 0;
  bool get _spentToday => checksToday >= _config.checksPerDay;

  static String _day(DateTime time) => '${time.year}-${time.month}-${time.day}';

  void _spend() => _config = _config.copyWith(
    usageDay: _day(clock()),
    usageToday: checksToday + 1,
  );

  void _forgetScreen() {
    _lastShot = null;
    _lastTitle = null;
    _lastLook = null;
    _lookedAt = null;
    _behindHidden = false;
    _suggestions = const [];
  }

  /// One round of background work. Does at most one model request.
  @visibleForTesting
  Future<void> tick() async {
    if (!running || _working) return;
    _working = true;
    try {
      unawaited(calendars?.refresh());
      _announceEvents();
      _announceCheckIn();
      if (busy || _spentToday) return;
      if (_quietUntil?.isAfter(clock()) ?? false) return;
      final task = _config.tasks
          .where((task) => task.dueAt(clock()))
          .firstOrNull;
      if (task != null) {
        await _check(task);
      } else if (watching) {
        await _watch();
      }
    } on AiRateLimitError catch (error) {
      _rest(const Duration(hours: 1), error.message);
    } on AiAuthError catch (error) {
      _rest(const Duration(minutes: 30), error.message);
    } on AiError catch (error) {
      _rest(const Duration(minutes: 10), error.message);
    } catch (error) {
      _rest(const Duration(minutes: 10), currentL.commonErrorDetail('$error'));
    } finally {
      _working = false;
    }
  }

  void _rest(Duration time, String why) {
    _quietUntil = clock().add(time);
    _problem = why;
    if (!_disposed) notifyListeners();
  }

  final _announced = <String>{};

  /// Calendar alerts cost nothing: they never leave the device.
  void _announceEvents() {
    if (!_config.calendarAlerts) return;
    final now = clock();
    for (final event in LiveAgenda.of(_events, now).ahead) {
      final minutes = event.start.difference(now).inMinutes + 1;
      if (minutes > 10) return;
      if (!_announced.add('${event.title}@${event.start}')) continue;
      _tell(
        AgentUpdateKind.calendar,
        currentL.agentEventSoon(minutes),
        title: event.title,
      );
    }
  }

  Future<void> _check(AgentTask task) async {
    final controller = await _ready();
    _spend();
    // Noted before asking, so a failing check waits its turn again.
    _editTask(task.id, (t) => t.copyWith(lastRun: clock()));
    final reply = await controller.askInBackground(
      systemPrompt: agentTaskSystemPrompt(_languageName),
      prompt: '${agentTaskPrompt(task)}\n\nNow: ${clock().toIso8601String()}',
      lookUp: true,
    );
    if (!running || !_config.tasks.any((t) => t.id == task.id && t.active)) {
      return;
    }
    _problem = null;
    final finding = agentFinding(reply);
    if (finding == null) {
      notifyListeners();
      return;
    }
    _editTask(task.id, (t) => t.copyWith(lastFinding: finding));
    _tell(AgentUpdateKind.task, finding, title: clipAgentText(task.prompt, 60));
  }

  Future<void> _watch() async {
    final now = clock();
    if (_snoozedUntil?.isAfter(now) ?? false) return;
    if (_lastLook != null &&
        now.difference(_lastLook!) <
            Duration(minutes: _config.lookEveryMinutes)) {
      return;
    }
    final reader = screen!;
    if (reader.idle() > _away) return;
    final window = reader.foreground();
    if (window == null || window.isLuma || window.title.isEmpty) return;
    final wholeScreen = _takesWholeScreen;
    final hidden = _isHidden(window, wholeScreen: wholeScreen);
    if (hidden != _behindHidden) {
      _behindHidden = hidden;
      notifyListeners();
    }
    if (hidden) return;

    final controller = await _ready();
    final shot = await reader.capture(window, wholeScreen: wholeScreen);
    // Whatever was switched off or opened while the picture was taken wins.
    if (!watching || pause == AgentPause.snoozed) return;
    final after = reader.foreground();
    if (after?.handle != window.handle || after?.title != window.title) return;
    _lastLook = now;
    if (shot == null) return;
    final last = _lastShot;
    final same =
        last != null &&
        _lastTitle == window.title &&
        shot.differenceFrom(last) < _sameScreen;
    _lastShot = shot;
    _lastTitle = window.title;
    if (same) return;

    _spend();
    _lookedAt = window.label;
    notifyListeners();
    final reply = await controller.askInBackground(
      systemPrompt: agentLookSystemPrompt(_languageName),
      prompt: agentLookPrompt(
        '${window.label}: ${window.title}',
        _config.updates
            .where((update) => update.kind == AgentUpdateKind.screen)
            .take(5),
      ),
      image: AiInputImage(
        mimeType: 'image/jpeg',
        data: base64Encode(shot.jpeg),
      ),
    );
    if (!watching || pause == AgentPause.snoozed) return;
    _problem = null;
    final look = AgentLook.parse(reply);
    _suggestions = look.questions;
    if (look.say case final say?) {
      _tell(AgentUpdateKind.screen, say, title: window.label);
    } else {
      _save(_config);
    }
  }

  String get _languageName => switch (language()) {
    'nl' => 'Dutch',
    'fr' => 'French',
    'es' => 'Spanish',
    'zh' => 'Chinese',
    _ => 'English',
  };

  /// luma's own window may have the password manager open, so while it can
  /// be seen only the window in use is pictured.
  bool get _takesWholeScreen =>
      _config.wholeScreen && !screen!.visibleForPrivacy().any((w) => w.isLuma);

  /// A whole-screen picture shows every window, so one hidden window
  /// anywhere on it is enough to leave it.
  bool _isHidden(ScreenWindow window, {required bool wholeScreen}) => [
    window,
    if (wholeScreen) ...screen!.visibleForPrivacy(),
  ].any((w) => w.hiddenBy(_config.hiddenWords));

  /// A picture because the user asked for one right now.
  Future<(ScreenShot?, String?)> _lookNow() async {
    final reader = screen;
    if (reader == null) return (null, currentL.agentScreenUnsupported);
    if (!_config.watchExplained) {
      return (null, currentL.agentScreenUnsupported);
    }
    if (!assistantFilesAllowed(settings.selectedPlanId)) {
      return (null, currentL.agentScreenNeedsPlan);
    }
    final window = reader.lastUsed();
    if (window == null) return (null, currentL.agentNothingOnScreen);
    final wholeScreen = _takesWholeScreen;
    if (_isHidden(window, wholeScreen: wholeScreen)) {
      return (null, currentL.agentHiddenWindow(window.label));
    }
    final shot = await reader.capture(window, wholeScreen: wholeScreen);
    return shot == null ? (null, currentL.agentNothingOnScreen) : (shot, null);
  }

  // ---- The Assistant tab ----------------------------------------------------

  /// Whether the island asked for the Assistant tab and the chat page has yet
  /// to show it.
  bool _showRequested = false;

  void requestView() {
    _showRequested = true;
    notifyListeners();
  }

  bool takeViewRequest() {
    final requested = _showRequested;
    _showRequested = false;
    return requested;
  }

  /// What the reply being worked out is busy with.
  ChatToolActivity? get runningTool {
    if (!_answering) return null;
    return _controller?.turnActivity.value
        .whereType<ChatToolActivity>()
        .where((tool) => tool.state == ChatToolState.running)
        .lastOrNull;
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    unawaited(_eventsSub?.cancel());
    speaker.speaking.removeListener(notifyListeners);
    calendars?.removeListener(notifyListeners);
    companion?.removeListener(notifyListeners);
    companion?.dispose();
    speaker.dispose();
    talk.removeListener(notifyListeners);
    talk.dispose();
    _controller?.removeListener(_onControllerChanged);
    _controller?.dispose();
    super.dispose();
  }
}

class AssistantAgentScope extends InheritedWidget {
  const AssistantAgentScope({
    super.key,
    required this.agent,
    required super.child,
  });

  final AssistantAgent? agent;

  static AssistantAgent of(BuildContext context) {
    final agent = maybeOf(context);
    assert(agent != null, 'AssistantAgentScope was not found');
    return agent!;
  }

  static AssistantAgent? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AssistantAgentScope>()?.agent;

  @override
  bool updateShouldNotify(AssistantAgentScope old) => old.agent != agent;
}
