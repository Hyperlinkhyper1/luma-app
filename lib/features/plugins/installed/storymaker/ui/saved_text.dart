import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../../theme/luma_theme.dart';

/// Text that saves itself shortly after the last key, and at once when the
/// field goes away. A change from another device only shows when nothing is
/// waiting to be saved here.
class SavedText {
  SavedText(
    String stored,
    this._save, {
    this.whileTyping = true,
    this.required = false,
  }) : _stored = stored,
       controller = TextEditingController(text: stored) {
    controller.addListener(_changed);
  }

  static const _pause = Duration(milliseconds: 600);

  final TextEditingController controller;
  final void Function(String text) _save;

  /// False for text that has to be finished first, such as a name.
  final bool whileTyping;

  /// Goes back to what it was when it is left empty.
  final bool required;

  String _stored;
  final _sent = <String>[];
  Timer? _timer;

  bool get _dirty => controller.text != _stored;

  void _changed() {
    _timer?.cancel();
    if (_dirty && whileTyping) _timer = Timer(_pause, flush);
  }

  void flush() {
    _timer?.cancel();
    if (!_dirty) return;
    if (required && controller.text.trim().isEmpty) {
      controller.text = _stored;
      return;
    }
    _stored = controller.text;
    _sent.add(_stored);
    _save(_stored);
  }

  /// Takes over what the database holds now.
  void sync(String text) {
    // The database answers every save, and may still be answering an older
    // one: that is not a change from elsewhere.
    final echo = _sent.indexOf(text);
    if (echo >= 0) {
      _sent.removeRange(0, echo + 1);
      return;
    }
    if (_dirty || text == _stored) return;
    _stored = text;
    controller.text = text;
  }

  void dispose() {
    flush();
    controller.dispose();
  }
}

class SavedTextField extends StatefulWidget {
  const SavedTextField({
    super.key,
    required this.text,
    required this.onSave,
    this.label,
    this.hint,
    this.style,
    this.plain = false,
    this.whileTyping = true,
    this.required = false,
    this.maxLines = 1,
    this.minLines,
  });

  final String text;
  final ValueChanged<String> onSave;
  final String? label;
  final String? hint;
  final TextStyle? style;

  /// Without a box around it, for titles.
  final bool plain;
  final bool whileTyping;
  final bool required;
  final int? maxLines;
  final int? minLines;

  @override
  State<SavedTextField> createState() => _SavedTextFieldState();
}

class _SavedTextFieldState extends State<SavedTextField> {
  late final _text = SavedText(
    widget.text,
    (text) => widget.onSave(text),
    whileTyping: widget.whileTyping,
    required: widget.required,
  );
  late final FocusNode _focus = FocusNode()
    ..addListener(() {
      if (!_focus.hasFocus) _text.flush();
    });

  @override
  void didUpdateWidget(SavedTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _text.sync(widget.text);
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return TextField(
      controller: _text.controller,
      focusNode: _focus,
      maxLines: widget.maxLines,
      minLines: widget.minLines,
      style: widget.style ?? TextStyle(color: luma.textPrimary, fontSize: 13.5),
      onSubmitted: (_) => _text.flush(),
      decoration: widget.plain
          ? InputDecoration(
              isDense: true,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 3),
              hintText: widget.hint,
              hintStyle: TextStyle(color: luma.textMuted),
            )
          : InputDecoration(
              isDense: true,
              labelText: widget.label,
              hintText: widget.hint,
            ),
    );
  }
}
