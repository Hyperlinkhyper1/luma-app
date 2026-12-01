import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';

/// A growing message field with a full-height send button, and a separate
/// row for the add menu, model settings and usage.
///
/// With [toolbarInside] the + menu and the send button move into a row at
/// the foot of the writing surface, and the row below holds only
/// [belowLeading] and the model controls — the roomier layout of the
/// new-chat screen.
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
    this.focusNode,
    this.autofocus = false,
    this.minLines = 1,
    this.attachments,
    this.hasAttachments = false,
    this.onStartTyping,
    this.onPaste,
  });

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

class _ChatInputBarState extends State<ChatInputBar> {
  TextEditingController? _ownController;
  FocusNode? _ownFocusNode;
  bool _hasText = false;

  TextEditingController get _controller =>
      widget.controller ?? (_ownController ??= TextEditingController());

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
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? _ownController)?.removeListener(_onTextChanged);
      _controller.addListener(_onTextChanged);
      _onTextChanged();
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _ownController?.dispose();
    _ownFocusNode?.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final hasText = _controller.text.trim().isNotEmpty;
    if (hasText == _hasText) return;
    setState(() => _hasText = hasText);
    if (hasText) widget.onStartTyping?.call();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    if (event.logicalKey == LogicalKeyboardKey.keyV &&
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
    if (!enter || HardwareKeyboard.instance.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    _submit();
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
    final luma = context.luma;
    final t = L.of(context);
    final blocked = !widget.enabled;
    final availableHeight =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    final touch = switch (Theme.of(context).platform) {
      TargetPlatform.android || TargetPlatform.iOS => true,
      _ => false,
    };
    final buttonSize = touch ? 42.0 : 34.0;
    final sendWidth = buttonSize + 6;
    const fontSize = 15.0;
    const lineHeight = 1.45;
    const verticalPadding = 6.0;
    final minFieldHeight = [
      buttonSize,
      widget.minLines * fontSize * lineHeight + verticalPadding * 2,
    ].reduce((a, b) => a > b ? a : b);
    final input = Focus(
      onFocusChange: (_) => setState(() {}),
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        enabled: !blocked,
        autofocus: widget.autofocus,
        minLines: 1,
        maxLines: touch || availableHeight < 600 ? 5 : 8,
        textCapitalization: TextCapitalization.sentences,
        keyboardType: TextInputType.multiline,
        textInputAction: switch (defaultTargetPlatform) {
          TargetPlatform.android ||
          TargetPlatform.iOS => TextInputAction.newline,
          _ => TextInputAction.send,
        },
        onSubmitted: (_) => _submit(),
        cursorColor: luma.accent,
        style: TextStyle(
          color: luma.textPrimary,
          fontSize: fontSize,
          height: lineHeight,
        ),
        decoration: InputDecoration(
          isCollapsed: true,
          contentPadding: const EdgeInsets.symmetric(vertical: verticalPadding),
          hintText: blocked
              ? t.assistantOutOfMessages
              : widget.hintText ?? t.assistantReplyHint,
          hintStyle: TextStyle(color: luma.textSecondary),
          border: InputBorder.none,
          filled: false,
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
                          SizedBox(width: sendWidth),
                        ],
                      ),
                    ),
                    PositionedDirectional(
                      top: 0,
                      bottom: 0,
                      end: 0,
                      width: sendWidth,
                      child: _SendButton(
                        width: sendWidth,
                        enabled: _canSend,
                        sending: widget.sending,
                        onTap: _submit,
                      ),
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
                      SizedBox(
                        width: buttonSize,
                        height: buttonSize,
                        child: _SendButton(
                          width: buttonSize,
                          enabled: _canSend,
                          sending: widget.sending,
                          onTap: _submit,
                        ),
                      ),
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
    required this.width,
    required this.enabled,
    required this.sending,
    required this.onTap,
  });

  /// The height follows the writing surface, so only the width is fixed.
  final double width;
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
        fixedSize: Size.fromWidth(width),
        minimumSize: Size(width, 0),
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
