import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import '../voice/voice_input.dart';

/// A growing message field with a square send button, and a separate
/// row for the add menu, model settings and usage.
///
/// With [toolbarInside] the + menu and the send button move into a row at
/// the foot of the writing surface, and the row below holds only
/// [belowLeading] and the model controls — the roomier layout of the
/// new-chat screen.
///
/// With [voiceInput] and nothing typed, the send button is a microphone:
/// tap to record, tap again to have what was said written into the field.
///
/// Enter sends; Shift+Enter inserts a newline.
class ChatInputBar extends StatefulWidget {
  const ChatInputBar({
    super.key,
    required this.onSend,
    required this.sending,
    required this.enabled,
    required this.caption,
    required this.modelSelector,
    this.leading,
    this.modeActions,
    this.footerLeading,
    this.belowLeading,
    this.toolbarInside = false,
    this.hintText,
    this.controller,
    this.initialText,
    this.focusNode,
    this.autofocus = false,
    this.minLines = 1,
    this.attachments,
    this.hasAttachments = false,
    this.onStartTyping,
    this.onPaste,
    this.voiceInput,
  });

  /// Turns the empty field's send button into a microphone.
  final VoiceInput? voiceInput;

  /// Puts the + menu and send button inside the writing surface.
  final bool toolbarInside;

  /// Left of the model controls under the field when [toolbarInside], e.g.
  /// the project picker.
  final Widget? belowLeading;

  final ValueChanged<String> onSend;
  final bool sending;
  final bool enabled;
  final String caption;

  /// Model, effort and usage controls below the writing surface.
  final Widget modelSelector;

  /// Rendered in the row below the field, after [footerLeading], e.g. the
  /// + menu.
  final Widget? leading;
  final Widget? modeActions;

  /// An optional shortcut alongside the model controls in a wide pane.
  final Widget? footerLeading;

  final String? hintText;

  /// Supply one to prefill the field from outside, e.g. a suggestion chip.
  final TextEditingController? controller;

  /// Seeds an internally controlled field when it opens with a draft.
  final String? initialText;

  /// Supply one to move focus into the field from outside.
  final FocusNode? focusNode;

  final bool autofocus;

  /// The new-chat composer can start taller than the reply box.
  final int minLines;
  final Widget? attachments;
  final bool hasAttachments;

  /// Called each time the field goes from empty to holding text, e.g. to
  /// load a local model while the message is still being written.
  final VoidCallback? onStartTyping;

  /// Called on Ctrl+V (Cmd+V), so files on the clipboard can be attached.
  final VoidCallback? onPaste;

  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

enum _Voice { idle, recording, transcribing }

class _ChatInputBarState extends State<ChatInputBar> {
  TextEditingController? _ownController;
  FocusNode? _ownFocusNode;
  bool _hasText = false;

  _Voice _voice = _Voice.idle;
  final _elapsed = ValueNotifier(Duration.zero);
  final _level = ValueNotifier(0.0);
  Timer? _voiceTimer;
  StreamSubscription<double>? _levelSub;

  TextEditingController get _controller {
    final controller = widget.controller;
    if (controller != null) return controller;
    final text = widget.initialText ?? '';
    return _ownController ??= TextEditingController.fromValue(
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
    );
  }

  FocusNode get _focusNode =>
      (widget.focusNode ?? (_ownFocusNode ??= FocusNode()))
        ..onKeyEvent = _onKey;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
    _hasText = _controller.text.trim().isNotEmpty;
  }

  @override
  void didUpdateWidget(ChatInputBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.voiceInput == null &&
        oldWidget.voiceInput != null &&
        _voice == _Voice.recording) {
      _stopVoiceTicker();
      _voice = _Voice.idle;
      unawaited(oldWidget.voiceInput!.recorder.cancel());
    }
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? _ownController)?.removeListener(_onTextChanged);
      _controller.addListener(_onTextChanged);
      _onTextChanged();
    }
  }

  @override
  void dispose() {
    if (_voice == _Voice.recording) {
      unawaited(widget.voiceInput?.recorder.cancel());
    }
    _stopVoiceTicker();
    _elapsed.dispose();
    _level.dispose();
    _controller.removeListener(_onTextChanged);
    _ownController?.dispose();
    _ownFocusNode?.dispose();
    super.dispose();
  }

  /// With nothing to send, the button records instead (and keeps doing so
  /// until the recording is finished, even if the user starts typing).
  bool get _micMode =>
      widget.voiceInput != null &&
      (_voice != _Voice.idle ||
          (!_hasText &&
              !widget.hasAttachments &&
              widget.enabled &&
              !widget.sending));

  void _stopVoiceTicker() {
    _voiceTimer?.cancel();
    _voiceTimer = null;
    unawaited(_levelSub?.cancel());
    _levelSub = null;
  }

  void _say(String message) {
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _startVoice() async {
    final voice = widget.voiceInput;
    if (voice == null || _voice != _Voice.idle) return;
    final t = L.of(context);
    setState(() => _voice = _Voice.recording);
    bool allowed;
    try {
      allowed = await voice.recorder.start();
    } catch (_) {
      if (!mounted) return;
      setState(() => _voice = _Voice.idle);
      _say(t.assistantVoiceRecordFailed);
      return;
    }
    if (!mounted) {
      unawaited(voice.recorder.cancel());
      return;
    }
    if (!allowed) {
      setState(() => _voice = _Voice.idle);
      _say(t.assistantVoiceNoPermission);
      return;
    }
    final started = DateTime.now();
    _elapsed.value = Duration.zero;
    _level.value = 0;
    _voiceTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      final elapsed = DateTime.now().difference(started);
      _elapsed.value = elapsed;
      if (elapsed >= VoiceInput.maxDuration) unawaited(_finishVoice());
    });
    try {
      _levelSub = voice.recorder.level.listen(
        (v) => _level.value = v,
        onError: (_) {},
      );
    } catch (_) {}
  }

  Future<void> _cancelVoice() async {
    if (_voice != _Voice.recording) return;
    _stopVoiceTicker();
    setState(() => _voice = _Voice.idle);
    try {
      await widget.voiceInput?.recorder.cancel();
    } catch (_) {}
  }

  Future<void> _finishVoice() async {
    final voice = widget.voiceInput;
    if (voice == null || _voice != _Voice.recording) return;
    final t = L.of(context);
    _stopVoiceTicker();
    setState(() => _voice = _Voice.transcribing);
    try {
      final clip = await voice.recorder.stop();
      if (clip == null) throw VoiceInputException(t.assistantVoiceNothingHeard);
      final text = await voice.transcribe(clip);
      if (!mounted) return;
      if (text.isEmpty) throw VoiceInputException(t.assistantVoiceNothingHeard);
      _insertTranscript(text);
    } on VoiceInputException catch (e) {
      if (mounted) _say(e.message);
    } catch (_) {
      if (mounted) _say(t.assistantVoiceRecordFailed);
    } finally {
      if (mounted) setState(() => _voice = _Voice.idle);
    }
  }

  /// Adds [text] where the cursor is (at the end when the field has no
  /// cursor), with a space between it and anything already typed.
  void _insertTranscript(String text) {
    final value = _controller.value;
    final selection = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    final before = value.text.substring(0, selection.start);
    final after = value.text.substring(selection.end);
    final lead = before.isEmpty || RegExp(r'\s$').hasMatch(before) ? '' : ' ';
    final trail = after.isEmpty || after.startsWith(RegExp(r'\s')) ? '' : ' ';
    final inserted = '$lead$text$trail';
    _controller.value = TextEditingValue(
      text: '$before$inserted$after',
      selection: TextSelection.collapsed(
        offset: before.length + lead.length + text.length,
      ),
    );
    _focusNode.requestFocus();
  }

  void _onActionTap() {
    if (!_micMode) return _submit();
    switch (_voice) {
      case _Voice.idle:
        unawaited(_startVoice());
      case _Voice.recording:
        unawaited(_finishVoice());
      case _Voice.transcribing:
        break;
    }
  }

  /// The send / mic button, with a discard button beside it while
  /// recording.
  Widget _actionButtons(double size) {
    final button = _micMode
        ? _VoiceButton(
            size: size,
            state: _voice,
            level: _level,
            onTap: _onActionTap,
          )
        : _SendButton(
            size: size,
            enabled: _canSend,
            sending: widget.sending,
            onTap: _submit,
          );
    if (_voice != _Voice.recording) {
      return SizedBox(width: size, height: size, child: button);
    }
    final luma = context.luma;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: size,
          child: IconButton(
            key: const ValueKey('voice-cancel'),
            tooltip: L.of(context).assistantVoiceCancel,
            onPressed: _cancelVoice,
            style: IconButton.styleFrom(
              fixedSize: Size.square(size),
              minimumSize: Size.square(size),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              foregroundColor: luma.textSecondary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
            ),
            iconSize: 19,
            icon: const Icon(Icons.close_rounded),
          ),
        ),
        const SizedBox(width: 4),
        SizedBox(width: size, height: size, child: button),
      ],
    );
  }

  double _actionWidth(double size) =>
      _voice == _Voice.recording ? size * 2 + 4 : size;

  String? _voiceHint(L t) => switch (_voice) {
    _Voice.idle => null,
    _Voice.recording => t.assistantVoiceListening(
      _formatElapsed(_elapsed.value),
    ),
    _Voice.transcribing => t.assistantVoiceTranscribing,
  };

  static String _formatElapsed(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  void _onTextChanged() {
    final hasText = _controller.text.trim().isNotEmpty;
    if (hasText == _hasText) return;
    setState(() => _hasText = hasText);
    if (hasText) widget.onStartTyping?.call();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        _voice == _Voice.recording) {
      unawaited(_cancelVoice());
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.keyV &&
        (keyboard.isControlPressed || keyboard.isMetaPressed) &&
        !keyboard.isAltPressed) {
      // Text still pastes as usual; files and pictures on the clipboard
      // are picked up alongside it.
      widget.onPaste?.call();
      return KeyEventResult.ignored;
    }
    final enter =
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (!enter) return KeyEventResult.ignored;

    final value = _controller.value;
    if (value.isComposingRangeValid && !value.composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    if (keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed ||
        event is KeyRepeatEvent) {
      return KeyEventResult.handled;
    }
    if (keyboard.isShiftPressed) {
      final selection = value.selection.isValid
          ? value.selection
          : TextSelection.collapsed(offset: value.text.length);
      Actions.invoke(
        node.context!,
        ReplaceTextIntent(
          value.copyWith(
            selection: TextSelection.collapsed(offset: selection.end),
          ),
          '\n',
          selection,
          SelectionChangedCause.keyboard,
        ),
      );
    } else {
      _submit();
    }
    return KeyEventResult.handled;
  }

  bool get _canSend =>
      (_hasText || widget.hasAttachments) && widget.enabled && !widget.sending;

  void _submit() {
    final typed = _controller.text.trim();
    if ((typed.isEmpty && !widget.hasAttachments) ||
        widget.sending ||
        !widget.enabled) {
      return;
    }
    final text = typed.isEmpty ? 'Please review the attached files.' : typed;
    _controller.clear();
    widget.onSend(text);
  }

  @override
  Widget build(BuildContext context) {
    final blocked = !widget.enabled;
    final availableHeight =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    final touch = switch (Theme.of(context).platform) {
      TargetPlatform.android || TargetPlatform.iOS => true,
      _ => false,
    };
    final buttonSize = touch ? 42.0 : 34.0;
    const fontSize = 15.0;
    const lineHeight = 1.45;
    const verticalPadding = 6.0;
    final minFieldHeight = [
      buttonSize,
      widget.minLines * fontSize * lineHeight + verticalPadding * 2,
    ].reduce((a, b) => a > b ? a : b);
    final input = Focus(
      onFocusChange: (_) => setState(() {}),
      child: ValueListenableBuilder<Duration>(
        valueListenable: _elapsed,
        builder: (context, _, _) => _buildField(
          context,
          blocked: blocked,
          touch: touch,
          availableHeight: availableHeight,
          fontSize: fontSize,
          lineHeight: lineHeight,
          verticalPadding: verticalPadding,
        ),
      ),
    );
    if (widget.toolbarInside) {
      return _buildToolbarInside(
        context,
        input: input,
        buttonSize: buttonSize,
        minTextHeight:
            widget.minLines * fontSize * lineHeight + verticalPadding * 2,
      );
    }
    return _buildDefault(
      context,
      input: input,
      buttonSize: buttonSize,
      minFieldHeight: minFieldHeight,
    );
  }

  Widget _buildField(
    BuildContext context, {
    required bool blocked,
    required bool touch,
    required double availableHeight,
    required double fontSize,
    required double lineHeight,
    required double verticalPadding,
  }) {
    final luma = context.luma;
    final t = L.of(context);
    return TextField(
      controller: _controller,
      focusNode: _focusNode,
      enabled: !blocked,
      autofocus: widget.autofocus,
      minLines: 1,
      maxLines: touch || availableHeight < 600 ? 5 : 8,
      textCapitalization: TextCapitalization.sentences,
      keyboardType: TextInputType.multiline,
      textInputAction: TextInputAction.newline,
      cursorColor: luma.accent,
      style: TextStyle(
        color: luma.textPrimary,
        fontSize: fontSize,
        height: lineHeight,
      ),
      decoration: InputDecoration(
        isCollapsed: true,
        contentPadding: EdgeInsets.symmetric(vertical: verticalPadding),
        hintText: blocked
            ? t.assistantOutOfMessages
            : _voiceHint(t) ?? widget.hintText ?? t.assistantReplyHint,
        hintStyle: TextStyle(
          color: _voice == _Voice.idle ? luma.textSecondary : luma.accent,
        ),
        border: InputBorder.none,
        filled: false,
      ),
    );
  }

  Widget _buildDefault(
    BuildContext context, {
    required Widget input,
    required double buttonSize,
    required double minFieldHeight,
  }) {
    final luma = context.luma;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          decoration: BoxDecoration(
            color: luma.surfaceHover,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _focusNode.hasFocus
                  ? luma.accent.withValues(alpha: 0.5)
                  : luma.border,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.modeActions != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                  child: widget.modeActions,
                ),
              if (widget.attachments != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                  child: widget.attachments,
                ),
              Padding(
                padding: const EdgeInsets.all(5),
                child: Stack(
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(minHeight: minFieldHeight),
                      child: Row(
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsetsDirectional.only(
                                start: 10,
                                end: 8,
                              ),
                              child: input,
                            ),
                          ),
                          SizedBox(width: _actionWidth(buttonSize)),
                        ],
                      ),
                    ),
                    PositionedDirectional(
                      bottom: 0,
                      end: 0,
                      height: buttonSize,
                      child: _actionButtons(buttonSize),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 3, 4, 0),
          child: LayoutBuilder(
            builder: (context, constraints) => Row(
              children: [
                if (widget.footerLeading != null && constraints.maxWidth >= 500)
                  widget.footerLeading!,
                if (widget.leading != null)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.4,
                    ),
                    child: widget.leading,
                  ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: widget.modelSelector,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.caption.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            widget.caption,
            textAlign: TextAlign.center,
            style: TextStyle(color: luma.textMuted, fontSize: 11.5),
          ),
        ],
      ],
    );
  }

  /// The text on top, a toolbar row (+ menu left, send right) at the foot of
  /// the same surface, and the project picker and model controls underneath.
  Widget _buildToolbarInside(
    BuildContext context, {
    required Widget input,
    required double buttonSize,
    required double minTextHeight,
  }) {
    final luma = context.luma;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          decoration: BoxDecoration(
            color: luma.surfaceHover,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: _focusNode.hasFocus
                  ? luma.accent.withValues(alpha: 0.5)
                  : luma.border,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.modeActions != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: widget.modeActions,
                ),
              if (widget.attachments != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: widget.attachments,
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: minTextHeight),
                  child: Align(alignment: Alignment.topLeft, child: input),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: LayoutBuilder(
                  builder: (context, constraints) => Row(
                    children: [
                      if (widget.leading != null)
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: constraints.maxWidth * 0.6,
                          ),
                          child: widget.leading,
                        ),
                      if (widget.footerLeading != null) widget.footerLeading!,
                      const Spacer(),
                      _actionButtons(buttonSize),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 8, 4, 0),
          child: LayoutBuilder(
            builder: (context, constraints) => Row(
              children: [
                if (widget.belowLeading != null)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.45,
                    ),
                    child: widget.belowLeading,
                  ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: widget.modelSelector,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({
    required this.size,
    required this.enabled,
    required this.sending,
    required this.onTap,
  });

  final double size;
  final bool enabled;
  final bool sending;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return IconButton(
      tooltip: L.of(context).commonSend,
      onPressed: enabled ? onTap : null,
      style: IconButton.styleFrom(
        fixedSize: Size.square(size),
        minimumSize: Size.square(size),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: luma.accent,
        foregroundColor: luma.onAccent,
        disabledBackgroundColor: luma.accentSubtle,
        disabledForegroundColor: luma.textSecondary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
      iconSize: 19,
      icon: sending
          ? SizedBox.square(
              dimension: 15,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: luma.accent,
              ),
            )
          : const Icon(Icons.arrow_upward_rounded),
    );
  }
}

/// The send button's place when nothing is typed: a microphone, then a
/// stop button that glows with the voice while recording, then a spinner
/// while the server writes down what was said.
class _VoiceButton extends StatelessWidget {
  const _VoiceButton({
    required this.size,
    required this.state,
    required this.level,
    required this.onTap,
  });

  final double size;
  final _Voice state;
  final ValueListenable<double> level;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final (tooltip, icon) = switch (state) {
      _Voice.idle => (t.assistantVoiceStart, Icons.mic_rounded),
      _Voice.recording => (t.assistantVoiceStop, Icons.stop_rounded),
      _Voice.transcribing => (t.assistantVoiceTranscribing, null),
    };
    final button = IconButton(
      key: ValueKey('voice-${state.name}'),
      tooltip: tooltip,
      onPressed: state == _Voice.transcribing ? null : onTap,
      style: IconButton.styleFrom(
        fixedSize: Size.square(size),
        minimumSize: Size.square(size),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: luma.accent,
        foregroundColor: luma.onAccent,
        disabledBackgroundColor: luma.accentSubtle,
        disabledForegroundColor: luma.textSecondary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
      iconSize: 19,
      icon: icon == null
          ? SizedBox.square(
              dimension: 15,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: luma.accent,
              ),
            )
          : Icon(icon),
    );
    if (state != _Voice.recording) return button;
    return ValueListenableBuilder<double>(
      valueListenable: level,
      builder: (context, value, child) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(9),
          boxShadow: [
            BoxShadow(
              color: luma.accent.withValues(alpha: 0.25 + 0.45 * value),
              blurRadius: 4 + 14 * value,
              spreadRadius: 1 + 3 * value,
            ),
          ],
        ),
        child: child,
      ),
      child: button,
    );
  }
}
