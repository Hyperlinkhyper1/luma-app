import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import '../../plugins/installed/calendar/calendar_repository.dart';
import '../assistant_greeting.dart';
import '../chat_turn_activity.dart';
import '../data/chat_repository.dart';
import '../voice/voice_input.dart';
import '../widgets/chat_activity_timeline.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/chat_markdown.dart';
import 'live_agenda.dart';
import 'live_moon.dart';
import 'reply_speaker.dart';
import 'live_talk.dart';

/// The Assistant side of the Chat / Assistant / Code switch: luma as someone
/// to talk to. Tap the moon, say something, and the answer is shown and read
/// aloud. Only the latest exchange is on screen; the whole conversation is
/// an ordinary chat, kept with the others.
class LiveAssistantView extends StatefulWidget {
  const LiveAssistantView({
    super.key,
    required this.name,
    required this.messages,
    required this.events,
    required this.thinking,
    required this.busy,
    required this.draft,
    required this.turnActivity,
    required this.voice,
    required this.speaker,
    required this.speakReplies,
    required this.onSpeakRepliesChanged,
    required this.language,
    required this.onSend,
    required this.onNew,
    required this.onOpenChat,
    required this.onOpenQrPlugin,
    this.readAloud = true,
    this.opener,
    this.onSkipOpener,
    this.onNotNow,
    this.privacy,
    this.problem,
    this.onMinute,
    this.header,
    this.clock = DateTime.now,
  });

  final String? name;

  /// The current conversation, or null before anything was said.
  final Stream<List<ChatMessageRecord>>? messages;
  final Stream<List<EventRecord>>? events;

  /// Whether a reply to this conversation is being worked out.
  final bool thinking;

  /// Whether the assistant is answering anywhere, this conversation or not.
  final bool busy;
  final ValueListenable<String> draft;
  final ValueListenable<List<ChatTurnActivity>> turnActivity;

  /// Null where talking isn't possible; typing always is.
  final VoiceInput? voice;
  final ReplySpeaker speaker;
  final bool speakReplies;
  final ValueChanged<bool> onSpeakRepliesChanged;

  /// The language replies are read in, as a code such as `nl`.
  final String language;
  final ValueChanged<String> onSend;
  final VoidCallback onNew;
  final VoidCallback onOpenChat;
  final VoidCallback onOpenQrPlugin;

  /// False while the island is reading the current reply aloud itself.
  final bool readAloud;

  /// What luma would like to know, before a conversation starts.
  final String? opener;
  final VoidCallback? onSkipOpener;
  final VoidCallback? onNotNow;

  /// Where the conversation goes and where it doesn't, in full.
  final String? privacy;

  /// Why the last thing said never made it into the conversation.
  final String? problem;

  /// Called every minute while this view exists.
  final VoidCallback? onMinute;

  /// Sits above the moon: what the always-on agent is up to.
  final Widget? header;
  final DateTime Function() clock;

  @override
  State<LiveAssistantView> createState() => _LiveAssistantViewState();
}

class _LiveAssistantViewState extends State<LiveAssistantView> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  /// Takes the keyboard while the moon is in use, so Escape reaches this
  /// view after a tap moved the focus out of the text field.
  final _viewFocus = FocusNode(skipTraversal: true);
  late final _talk = LiveTalk(onText: _onHeard, clock: widget.clock);

  StreamSubscription<List<ChatMessageRecord>>? _messagesSub;
  List<ChatMessageRecord> _messages = const [];
  StreamSubscription<List<EventRecord>>? _eventsSub;
  List<EventRecord> _events = const [];
  Timer? _minute;
  late LiveAgenda _agenda = LiveAgenda.of(_events, widget.clock());

  /// Set while a reply is on its way, so only one that arrives while this
  /// view is open is read aloud, not whatever an older chat ends with.
  late bool _awaitingReply = widget.thinking;

  @override
  void initState() {
    super.initState();
    _listenToMessages();
    _listenToEvents();
    widget.speaker.speaking.addListener(_rebuild);
    _talk.addListener(_rebuild);
    _minute = Timer.periodic(const Duration(minutes: 1), (_) => _onMinute());
  }

  @override
  void didUpdateWidget(LiveAssistantView old) {
    super.didUpdateWidget(old);
    if (old.messages != widget.messages) {
      _messages = const [];
      _listenToMessages();
    }
    if (old.events != widget.events) _listenToEvents();
    if (old.voice != null && widget.voice == null) _talk.cancel();
    if (widget.thinking) {
      _awaitingReply = true;
    } else if (old.thinking) {
      _readReplyAloud();
    }
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  void _readClock() {
    if (!mounted) return;
    setState(() => _agenda = LiveAgenda.of(_events, widget.clock()));
  }

  void _onMinute() {
    _readClock();
    widget.onMinute?.call();
  }

  void _listenToMessages() {
    _messagesSub?.cancel();
    _messagesSub = widget.messages?.listen((messages) {
      if (!mounted) return;
      setState(() => _messages = messages);
      if (!widget.thinking) _readReplyAloud();
    });
  }

  void _listenToEvents() {
    _eventsSub?.cancel();
    _eventsSub = widget.events?.listen((events) {
      _events = events;
      _readClock();
    }, onError: (_) {});
  }

  /// Speaks the reply that was just saved. The turn ending and the saved
  /// message reaching this view happen in either order, so both call this.
  void _readReplyAloud() {
    if (!_awaitingReply || _messages.isEmpty) return;
    final last = _messages.last;
    if (last.role == 'user') return;
    _awaitingReply = false;
    if (last.role != 'assistant' || !widget.speakReplies) return;
    if (!widget.readAloud) return;
    if (_talk.mic != LiveMic.off || !TickerMode.valuesOf(context).enabled)
      return;
    final text = spokenText(last.content);
    // Speaking rebuilds this view, which may be in the middle of a build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.speaker.speak(text, language: widget.language);
    });
  }

  LiveMood get _mood => switch (_talk.mic) {
    LiveMic.recording => LiveMood.listening,
    LiveMic.transcribing => LiveMood.thinking,
    _ when widget.thinking => LiveMood.thinking,
    _ when widget.speaker.speaking.value => LiveMood.speaking,
    _ => LiveMood.idle,
  };

  void _onMoonTap() {
    _viewFocus.requestFocus();
    if (widget.speaker.speaking.value) {
      widget.speaker.stop();
    } else if (_talk.mic == LiveMic.recording) {
      unawaited(_talk.finish());
    } else if (_talk.mic == LiveMic.off && !widget.busy) {
      unawaited(_startVoice());
    }
  }

  Future<void> _startVoice() async {
    final voice = widget.voice;
    if (voice == null) {
      _focus.requestFocus();
      return;
    }
    await _talk.start(voice);
  }

  void _onHeard(String text) {
    if (!mounted) return;
    // Another chat may have started answering meanwhile; keep the words.
    if (widget.busy) {
      _text.text = text;
    } else {
      _send(text);
    }
  }

  bool get _canSend => !widget.busy && _talk.mic == LiveMic.off;

  void _send(String text) {
    widget.speaker.stop();
    _talk.clearProblem();
    widget.onSend(text);
  }

  void _submit() {
    final text = _text.text.trim();
    if (text.isEmpty || !_canSend) return;
    _text.clear();
    _send(text);
  }

  void _escape() {
    widget.speaker.stop();
    _talk.cancel();
  }

  void _startOver() {
    widget.speaker.stop();
    _awaitingReply = false;
    _talk.clearProblem();
    widget.onNew();
  }

  @override
  void dispose() {
    widget.speaker.speaking.removeListener(_rebuild);
    widget.speaker.stop();
    _talk.removeListener(_rebuild);
    _talk.dispose();
    _minute?.cancel();
    _messagesSub?.cancel();
    _eventsSub?.cancel();
    _text.dispose();
    _focus.dispose();
    _viewFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final started = _messages.isNotEmpty || widget.thinking;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _escape},
      child: Focus(
        focusNode: _viewFocus,
        child: LayoutBuilder(
          builder: (context, box) {
            final gutter = box.maxWidth < 560 ? 14.0 : 32.0;
            final moon = math.max(
              120.0,
              math.min(
                math.min(box.maxWidth - gutter * 2, 520.0),
                box.maxHeight *
                    (started || widget.opener != null ? 0.4 : 0.56),
              ),
            );
            return Padding(
              padding: EdgeInsets.fromLTRB(
                gutter,
                0,
                gutter,
                gutter == 14 ? 10 : 24,
              ),
              child: Column(
                children: [
                  ?widget.header,
                  Expanded(
                    child: started
                        ? _conversation(context, moon)
                        : _welcome(context, moon),
                  ),
                  const SizedBox(height: 14),
                  _dock(context, narrow: box.maxWidth < 560),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _moon(BuildContext context, double size) {
    final t = L.of(context);
    final mood = _mood;
    final label = switch (mood) {
      LiveMood.listening => t.liveMoonFinish,
      LiveMood.thinking => t.assistantActivityThinking,
      LiveMood.speaking => t.liveMoonStopSpeaking,
      LiveMood.idle => widget.voice == null ? t.liveMoonType : t.liveMoonTalk,
    };
    return Tooltip(
      message: label,
      waitDuration: const Duration(milliseconds: 700),
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: label,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: mood == LiveMood.thinking ? null : _onMoonTap,
            customBorder: const CircleBorder(),
            hoverColor: Colors.transparent,
            highlightColor: Colors.transparent,
            splashFactory: NoSplash.splashFactory,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: size),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 420),
              curve: Curves.easeOutCubic,
              builder: (context, size, _) => LiveMoon(
                size: size,
                mood: mood,
                agenda: _agenda,
                level: _talk.level,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _welcome(BuildContext context, double moon) {
    final luma = context.luma;
    final t = L.of(context);
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: box.maxHeight,
            minWidth: box.maxWidth,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _moon(context, moon),
              const SizedBox(height: 18),
              AssistantGreeting(
                name: widget.name,
                textAlign: TextAlign.center,
                clock: widget.clock,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontFamily: chatSerifFamily,
                  fontFamilyFallback: chatSerifFallback,
                  fontSize: box.maxWidth < 500 ? 26 : 32,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 10),
              _micStatus(context) ??
                  Text(
                    _agenda.briefing(context),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: luma.textSecondary, fontSize: 15),
                  ),
              const SizedBox(height: 20),
              if (widget.opener case final opener?)
                _question(context, opener)
              else
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  children: [
                    for (final line in [
                      t.liveTryCalendar,
                      t.liveTryNotes,
                      t.liveTryNews,
                    ])
                      TextButton(
                        onPressed: _canSend ? () => _send(line) : null,
                        style: TextButton.styleFrom(
                          foregroundColor: luma.textSecondary,
                          textStyle: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                        child: Text(t.liveTryQuote(line)),
                      ),
                  ],
                ),
              if (widget.privacy != null) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => _showPrivacy(context, widget.privacy!),
                  style: TextButton.styleFrom(
                    foregroundColor: luma.textMuted,
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  icon: const Icon(Icons.lock_outline_rounded, size: 14),
                  label: Text(t.companionPrivate),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _question(BuildContext context, String question) {
    final luma = context.luma;
    final t = L.of(context);
    final quiet = TextButton.styleFrom(
      foregroundColor: luma.textSecondary,
      textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w400),
    );
    return Column(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Text(
            question,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 18,
              height: 1.4,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          children: [
            TextButton(
              onPressed: widget.onSkipOpener,
              style: quiet,
              child: Text(t.companionSomethingElse),
            ),
            TextButton(
              onPressed: widget.onNotNow,
              style: quiet,
              child: Text(t.companionNotNow),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _showPrivacy(BuildContext context, String text) =>
      showDialog<void>(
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
              t.companionPrivacyHeading,
              style: TextStyle(color: luma.textPrimary),
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: SingleChildScrollView(
                child: Text(
                  text,
                  style: TextStyle(
                    color: luma.textSecondary,
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  t.commonClose,
                  style: TextStyle(color: luma.accent),
                ),
              ),
            ],
          );
        },
      );

  Widget _conversation(BuildContext context, double moon) {
    final luma = context.luma;
    final asked = _messages.lastIndexWhere((m) => m.role == 'user');
    final replies = _messages.sublist(asked + 1);
    return Column(
      children: [
        _moon(context, moon),
        const SizedBox(height: 6),
        Expanded(
          child: SingleChildScrollView(
            key: ValueKey(asked < 0 ? null : _messages[asked].id),
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (asked >= 0)
                      Text(
                        _messages[asked].content,
                        textAlign: TextAlign.center,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: luma.textSecondary,
                          fontSize: 15,
                          height: 1.45,
                        ),
                      ),
                    const SizedBox(height: 10),
                    ?_micStatus(context),
                    for (final reply in replies)
                      ChatBubble(
                        key: ValueKey(reply.id),
                        message: reply,
                        isLast: identical(reply, replies.last),
                        onOpenQrPlugin: widget.onOpenQrPlugin,
                      ),
                    if (widget.thinking && replies.isEmpty) _pending(context),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The reply as it streams in; before that, what luma is busy with.
  Widget _pending(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.draft, widget.turnActivity]),
    builder: (context, _) {
      final draft = widget.draft.value;
      if (draft.isNotEmpty) {
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: ChatMarkdown(source: draft),
        );
      }
      final t = L.of(context);
      final running = widget.turnActivity.value
          .whereType<ChatToolActivity>()
          .where((tool) => tool.state == ChatToolState.running)
          .lastOrNull;
      if (running == null) return _Status(t.assistantActivityThinking);
      final label = chatToolLabel(running, t);
      final detail = running.detail;
      return _Status(detail == null ? label : '$label · $detail');
    },
  );

  /// What the microphone is up to, or what went wrong with it; null when
  /// there is nothing to say.
  Widget? _micStatus(BuildContext context) {
    final t = L.of(context);
    return switch (_talk.mic) {
      LiveMic.recording => _Status(t.liveListening),
      LiveMic.transcribing => _Status(t.assistantVoiceTranscribing),
      _ => switch (_talk.problem ?? widget.problem) {
        final problem? => _Status(problem, color: context.luma.danger),
        null => null,
      },
    };
  }

  Widget _dock(BuildContext context, {required bool narrow}) {
    final luma = context.luma;
    final t = L.of(context);
    final touch = switch (Theme.of(context).platform) {
      TargetPlatform.android || TargetPlatform.iOS => true,
      _ => false,
    };
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 680),
      child: Row(
        children: [
          if (widget.speaker.available) ...[
            _DockButton(
              icon: widget.speakReplies
                  ? Icons.volume_up_rounded
                  : Icons.volume_off_rounded,
              tooltip: widget.speakReplies ? t.liveMute : t.liveUnmute,
              onTap: () {
                if (widget.speakReplies) widget.speaker.stop();
                widget.onSpeakRepliesChanged(!widget.speakReplies);
              },
            ),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: luma.surface,
                shape: context.lumaDecor.buttonShape(
                  side: BorderSide(color: luma.border),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _text,
                      focusNode: _focus,
                      autofocus: !touch,
                      onEditingComplete: _submit,
                      textInputAction: TextInputAction.send,
                      textCapitalization: TextCapitalization.sentences,
                      cursorColor: luma.accent,
                      style: TextStyle(color: luma.textPrimary, fontSize: 14.5),
                      decoration: InputDecoration(
                        isDense: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                        hintText: widget.opener != null
                            ? t.companionAnswerHint
                            : widget.voice == null || narrow
                            ? t.liveTypeHint
                            : t.liveTalkOrTypeHint,
                        hintStyle: TextStyle(
                          color: luma.textMuted,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                  ),
                  ValueListenableBuilder(
                    valueListenable: _text,
                    builder: (context, value, _) => _DockButton(
                      icon: Icons.arrow_upward_rounded,
                      tooltip: t.liveSend,
                      color: luma.accent,
                      onTap: value.text.trim().isEmpty || !_canSend
                          ? null
                          : _submit,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
          if (_messages.isNotEmpty) ...[
            const SizedBox(width: 6),
            _DockButton(
              icon: Icons.forum_outlined,
              tooltip: t.liveOpenChat,
              onTap: widget.onOpenChat,
            ),
            _DockButton(
              icon: Icons.add_rounded,
              tooltip: t.liveStartOver,
              onTap: widget.thinking || _talk.mic != LiveMic.off
                  ? null
                  : _startOver,
            ),
          ],
        ],
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status(this.text, {this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      text,
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: color ?? context.luma.accent, fontSize: 15),
    ),
  );
}

class _DockButton extends StatelessWidget {
  const _DockButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      icon: Icon(icon),
      iconSize: 20,
      color: color ?? luma.textSecondary,
      disabledColor: luma.textMuted.withValues(alpha: 0.5),
      hoverColor: luma.surfaceHover,
    );
  }
}
