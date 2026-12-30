import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:hotkey_manager/hotkey_manager.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'audio_tools_repository.dart';
import 'soundboard.dart';

/// The user's own sounds, one button each.
class SoundboardCard extends StatefulWidget {
  const SoundboardCard({super.key, required this.repo});
  final AudioToolsRepository repo;

  @override
  State<SoundboardCard> createState() => _SoundboardCardState();
}

class _SoundboardCardState extends State<SoundboardCard> {
  bool _dropping = false;

  Soundboard get _board => widget.repo.soundboard;

  void _say(String text) => ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(text)));

  Future<void> _pick() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: kSoundExtensions,
      allowMultiple: true,
    );
    await _add([for (final f in result?.files ?? const []) ?f.path]);
  }

  Future<void> _add(List<String> paths) async {
    final refused = await _board.add(paths);
    if (!mounted || refused.isEmpty) return;
    _say(L.of(context).audioToolsSoundsRefused(refused.join(', ')));
  }

  Future<void> _toggle(SoundClip clip) async {
    if (await _board.toggle(clip.id) || !mounted) return;
    _say(L.of(context).audioToolsSoundMissing);
  }

  Future<void> _edit(SoundClip clip) => showDialog<void>(
    context: context,
    builder: (_) => _SoundDialog(board: _board, id: clip.id),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _board,
    builder: (context, _) {
      final luma = context.luma;
      final t = L.of(context);
      final board = _board;
      final small = TextStyle(color: luma.textSecondary, fontSize: 12.5);
      final add = IntrinsicWidth(
        child: LumaGhostButton(
          label: t.audioToolsAddSounds,
          icon: Icons.add_rounded,
          onTap: board.adding ? null : _pick,
        ),
      );
      return DropTarget(
        onDragEntered: (_) => setState(() => _dropping = true),
        onDragExited: (_) => setState(() => _dropping = false),
        onDragDone: (drop) {
          setState(() => _dropping = false);
          _add([for (final f in drop.files) f.path]);
        },
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: context.lumaDecor.cardBorderRadius,
            border: _dropping ? Border.all(color: luma.accent, width: 2) : null,
          ),
          child: LumaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Text(
                      t.audioToolsSoundboard,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (board.anyPlaying)
                          IntrinsicWidth(
                            child: LumaGhostButton(
                              label: t.audioToolsStopSounds,
                              icon: Icons.stop_rounded,
                              onTap: board.stopAll,
                            ),
                          ),
                        add,
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (board.clips.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(t.audioToolsSoundsEmpty, style: small),
                  )
                else ...[
                  if (!widget.repo.microphoneOn) ...[
                    Text(t.audioToolsSoundsOnlyYou, style: small),
                    const SizedBox(height: 10),
                  ],
                  LayoutBuilder(
                    builder: (context, box) {
                      const gap = 10.0;
                      final columns = (box.maxWidth / 230).floor().clamp(1, 6);
                      final width =
                          (box.maxWidth - gap * (columns - 1)) / columns;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final clip in board.clips)
                            SizedBox(
                              width: width,
                              child: _SoundButton(
                                clip: clip,
                                playing: board.isPlaying(clip.id),
                                onTap: () => _toggle(clip),
                                onEdit: () => _edit(clip),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        Icons.volume_up_rounded,
                        size: 18,
                        color: luma.textSecondary,
                      ),
                      Expanded(
                        child: Slider(
                          value: board.volume,
                          semanticFormatterCallback: _percent,
                          onChanged: board.setVolume,
                        ),
                      ),
                      SizedBox(
                        width: 44,
                        child: Text(
                          _percent(board.volume),
                          textAlign: TextAlign.end,
                          style: small,
                        ),
                      ),
                    ],
                  ),
                  MergeSemantics(
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            t.audioToolsHearSounds,
                            style: TextStyle(
                              color: luma.textPrimary,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        Switch(value: board.hear, onChanged: board.setHear),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

String _percent(double value) => '${(value * 100).round()}%';

class _SoundButton extends StatelessWidget {
  const _SoundButton({
    required this.clip,
    required this.playing,
    required this.onTap,
    required this.onEdit,
  });

  final SoundClip clip;
  final bool playing;
  final VoidCallback onTap;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final hotKey = clip.hotKey;
    final radius = BorderRadius.circular(10);
    return Material(
      color: playing ? luma.accentSubtle : luma.surfaceHover,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: playing ? luma.accent : luma.border),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
          child: Row(
            children: [
              Icon(
                playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
                color: luma.accent,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      clip.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (hotKey != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: HotKeyVirtualView(hotKey: hotKey),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: t.audioToolsSoundSettings(clip.name),
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.tune_rounded,
                  size: 18,
                  color: luma.textSecondary,
                ),
                onPressed: onEdit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Name, volume, shortcut and removal of one sound.
class _SoundDialog extends StatefulWidget {
  const _SoundDialog({required this.board, required this.id});
  final Soundboard board;
  final String id;

  @override
  State<_SoundDialog> createState() => _SoundDialogState();
}

class _SoundDialogState extends State<_SoundDialog> {
  late final TextEditingController _name = TextEditingController(
    text: _clip?.name,
  );
  bool _recording = false;
  HotKey? _recorded;
  String? _problem;

  SoundClip? get _clip {
    for (final c in widget.board.clips) {
      if (c.id == widget.id) return c;
    }
    return null;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _done() async {
    final t = L.of(context);
    final recorded = _recorded;
    if (recorded != null) {
      if (!isUsableSoundShortcut(recorded)) {
        setState(() => _problem = t.audioToolsShortcutNeedsModifier);
        return;
      }
      if (!await widget.board.setHotKey(widget.id, recorded)) {
        if (mounted) setState(() => _problem = t.audioToolsShortcutTaken);
        return;
      }
    }
    widget.board.rename(widget.id, _name.text);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.board,
    builder: (context, _) {
      final clip = _clip;
      if (clip == null) return const SizedBox.shrink();
      final luma = context.luma;
      final t = L.of(context);
      final label = TextStyle(color: luma.textSecondary, fontSize: 12.5);
      final hotKey = clip.hotKey;
      return AlertDialog(
        backgroundColor: luma.surface,
        content: SizedBox(
          width: lumaDialogWidth(context, 340),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _name,
                  style: TextStyle(color: luma.textPrimary),
                  onTap: () => setState(() => _recording = false),
                  onSubmitted: (_) => _done(),
                ),
                const SizedBox(height: 16),
                Text(
                  '${t.audioToolsSoundVolume}: ${_percent(clip.volume)}',
                  style: label,
                ),
                Slider(
                  value: clip.volume,
                  semanticFormatterCallback: _percent,
                  onChanged: (v) => widget.board.setClipVolume(clip.id, v),
                ),
                const SizedBox(height: 8),
                Text(t.audioToolsShortcut, style: label),
                const SizedBox(height: 6),
                if (_recording) ...[
                  HotKeyRecorder(
                    initalHotKey: hotKey,
                    onHotKeyRecorded: (key) => _recorded = key,
                  ),
                  const SizedBox(height: 4),
                  Text(t.autoClickerPressNewHotkey, style: label),
                ] else
                  Row(
                    children: [
                      if (hotKey != null) ...[
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: HotKeyVirtualView(hotKey: hotKey),
                          ),
                        ),
                        IconButton(
                          tooltip: t.audioToolsShortcutRemove,
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: luma.textSecondary,
                          ),
                          onPressed: () =>
                              widget.board.setHotKey(clip.id, null),
                        ),
                        const SizedBox(width: 8),
                      ],
                      LumaGhostButton(
                        label: t.audioToolsShortcutSet,
                        icon: Icons.keyboard_rounded,
                        onTap: () {
                          FocusManager.instance.primaryFocus?.unfocus();
                          setState(() => _recording = true);
                        },
                      ),
                    ],
                  ),
                if (_problem != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _problem!,
                    style: TextStyle(color: luma.danger, fontSize: 12.5),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              widget.board.remove(clip.id);
            },
            child: Text(t.commonRemove, style: TextStyle(color: luma.danger)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(t.commonCancel),
          ),
          TextButton(onPressed: _done, child: Text(t.commonSave)),
        ],
      );
    },
  );
}
