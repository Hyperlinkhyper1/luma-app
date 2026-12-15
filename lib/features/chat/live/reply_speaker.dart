import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:win32/win32.dart';

/// Reads the live assistant's replies aloud. [speaking] is true until the
/// last word is out.
abstract class ReplySpeaker {
  factory ReplySpeaker() =>
      Platform.isWindows ? WindowsReplySpeaker() : SilentReplySpeaker();

  /// Whether this device can speak at all.
  bool get available;

  ValueListenable<bool> get speaking;

  /// Says [text] in [language] (a code such as `nl`), replacing anything
  /// still being said.
  void speak(String text, {required String language});

  void stop();

  void dispose();
}

/// For devices luma has no voice for yet.
class SilentReplySpeaker implements ReplySpeaker {
  @override
  bool get available => false;

  @override
  final ValueNotifier<bool> speaking = ValueNotifier(false);

  @override
  void speak(String text, {required String language}) {}

  @override
  void stop() {}

  @override
  void dispose() => speaking.dispose();
}

/// Speaks with the voices installed in Windows, so nothing leaves the
/// device. Windows picks the voice that matches the language.
class WindowsReplySpeaker implements ReplySpeaker {
  static const _async = 1;
  static const _purge = 2;
  static const _isXml = 8;
  static const _isNotXml = 16;
  static const _done = 1;

  static const _languageIds = {
    'en': '409',
    'nl': '413',
    'fr': '40C',
    'es': 'C0A',
    'zh': '804',
    'de': '407',
    'it': '410',
    'pt': '416',
    'pl': '415',
    'ja': '411',
  };

  SpVoice? _voice;
  bool _failed = false;
  Timer? _poll;

  @override
  bool get available => !_failed;

  @override
  final ValueNotifier<bool> speaking = ValueNotifier(false);

  SpVoice? _open() {
    if (_voice != null || _failed) return _voice;
    try {
      final hr = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
      if (FAILED(hr) && hr != RPC_E_CHANGED_MODE) {
        _failed = true;
        return null;
      }
      _voice = SpVoice.createInstance();
    } catch (_) {
      _failed = true;
    }
    return _voice;
  }

  static bool _say(SpVoice voice, String text, int flags) {
    final pointer = text.toNativeUtf16(allocator: calloc);
    try {
      return SUCCEEDED(voice.speak(pointer, flags, nullptr));
    } finally {
      calloc.free(pointer);
    }
  }

  @override
  void speak(String text, {required String language}) {
    if (text.trim().isEmpty) return;
    final voice = _open();
    if (voice == null) return;
    final id = _languageIds[language];
    final started =
        (id != null &&
            _say(
              voice,
              '<lang langid="$id">${_escape(text)}</lang>',
              _async | _purge | _isXml,
            )) ||
        _say(voice, text, _async | _purge | _isNotXml);
    if (!started) return;
    speaking.value = true;
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(milliseconds: 150), (_) {
      if (_finished(voice)) _settle();
    });
  }

  static bool _finished(SpVoice voice) {
    final status = calloc<SPVOICESTATUS>();
    try {
      return FAILED(voice.getStatus(status, nullptr)) ||
          status.ref.dwRunningState == _done;
    } finally {
      calloc.free(status);
    }
  }

  static String _escape(String text) => text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  void _settle() {
    _poll?.cancel();
    _poll = null;
    speaking.value = false;
  }

  @override
  void stop() {
    final voice = _voice;
    if (voice == null || !speaking.value) return;
    _say(voice, '', _async | _purge);
    _settle();
  }

  @override
  void dispose() {
    stop();
    final voice = _voice;
    _voice = null;
    if (voice != null) {
      voice.detach();
      voice.release();
      free(voice.ptr);
    }
    speaking.dispose();
  }
}

/// The part of a Markdown [reply] worth hearing: no code, tables, links or
/// markup, and at most [limit] characters, ending on a whole sentence. The
/// rest stays on screen.
String spokenText(String reply, {int limit = 700}) {
  final text = reply
      .replaceAll(RegExp(r'```[\s\S]*?(```|$)'), ' ')
      .replaceAll(RegExp(r'^\s*\|.*$', multiLine: true), ' ')
      .replaceAllMapped(RegExp(r'!?\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!)
      .replaceAll(RegExp(r'https?://\S+'), ' ')
      .replaceAll(
        RegExp(r'^[ \t]*(#{1,6}|>|[-*+]|-{3,})([ \t]+|$)', multiLine: true),
        '',
      )
      .replaceAll(RegExp(r'[*`~]|__'), '')
      .replaceAllMapped(
        RegExp(r'([^\s.!?:;,。！？])[ \t]*\n\s*'),
        (m) => '${m[1]}. ',
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (text.length <= limit) return text;
  final head = text.substring(0, limit);
  final end = head.lastIndexOf(RegExp(r'[.!?](?=\s)|[。！？]'));
  if (end > 0) return head.substring(0, end + 1);
  final space = head.lastIndexOf(' ');
  return head.substring(0, space > 0 ? space : limit);
}
