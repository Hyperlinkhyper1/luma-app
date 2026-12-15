import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../l10n/current_l.dart';
import '../../../sync/sync_service.dart';
import 'transcribe_api.dart';
import 'voice_input.dart';

/// Voice typing through the luma server. [input] stays null until the
/// server says the operator switched it on, and while this device may not
/// talk to the server at all.
class ServerVoiceInput extends ChangeNotifier {
  ServerVoiceInput(this._sync) {
    _sync.addListener(_onSyncChanged);
    _onSyncChanged();
  }

  final SyncService _sync;
  bool _enabled = false;
  bool? _checkedReady;
  bool _disposed = false;
  MicVoiceRecorder? _recorder;
  VoiceInput? _input;

  VoiceInput? get input {
    if (!_enabled) return null;
    return _input ??= VoiceInput(
      recorder: _recorder ??= MicVoiceRecorder(),
      transcribe: _transcribe,
    );
  }

  void _onSyncChanged() {
    final ready = _sync.serverReady;
    if (ready == _checkedReady) return;
    _checkedReady = ready;
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final enabled =
        _sync.serverReady &&
        ((await _sync.aiStatus())?.transcribeEnabled ?? false);
    if (_disposed || enabled == _enabled) return;
    _enabled = enabled;
    notifyListeners();
  }

  Future<String> _transcribe(VoiceClip clip) async {
    final url = _sync.serverUrl;
    if (!_sync.serverReady || url == null) {
      throw VoiceInputException(currentL.assistantVoiceSignIn);
    }
    final api = TranscribeApi(url, token: _sync.authToken);
    try {
      return await api.transcribe(clip);
    } finally {
      api.close();
      _sync.notifyAiUsageChanged();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _sync.removeListener(_onSyncChanged);
    _recorder?.dispose();
    super.dispose();
  }
}
