import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import '../../media/ffmpeg_service.dart';
import '../export/audio_mix.dart';
import '../export/video_exporter.dart';
import '../model/video_editor_controller.dart';
import '../model/video_project.dart';
import '../model/video_project_store.dart';
import '../render/frame_renderer.dart';
import '../render/media_cache.dart';
import 'editor_widgets.dart';
import 'export_dialog.dart';
import 'inspector_panel.dart';
import 'library_panel.dart';
import 'preview_stage.dart';
import 'timeline.dart';

/// The editor: library on the left, preview in the middle, what is selected
/// on the right, timeline along the bottom.
class VideoEditor extends StatefulWidget {
  const VideoEditor({
    super.key,
    required this.project,
    required this.store,
    required this.onClose,
    this.startTab = LibraryTab.modules,
  });

  final VideoProject project;
  final VideoProjectStore store;
  final VoidCallback onClose;
  final LibraryTab startTab;

  @override
  State<VideoEditor> createState() => _VideoEditorState();
}

class _VideoEditorState extends State<VideoEditor>
    with SingleTickerProviderStateMixin {
  late final VideoEditorController _c = VideoEditorController(widget.project);
  final MediaCache _cache = MediaCache();
  late final Listenable _repaint =
      Listenable.merge([_c, _c.playhead, _cache]);
  late FrameRenderer _renderer;
  late LibraryTab _tab = widget.startTab;

  double _zoom = 46;
  bool _zoomSet = false;

  /// Off while another page is in front. The editor stays alive behind it and
  /// may still hold the keyboard.
  bool _visible = true;
  bool _importing = false;
  bool _dropping = false;
  String? _notice;
  Timer? _noticeTimer;

  Timer? _saveTimer;
  late VideoProject _saved = widget.project;

  late final Ticker _ticker;
  double _playFrom = 0;
  bool _playing = false;
  bool _mixing = false;
  VideoProject? _playingProject;
  AudioPlayer? _player;
  String? _mixPath;
  String? _mixSignature;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _c.addListener(_changed);
    if (_c.project.clips.isNotEmpty) {
      _c.seek(math.min(1.6, _c.project.clips.first.duration * 0.5));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _renderer = FrameRenderer(
      source: _cache,
      locale: Localizations.localeOf(context).languageCode,
    );
    _visible = TickerMode.valuesOf(context).enabled;
    if (!_visible && _playing) scheduleMicrotask(_pause);
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _noticeTimer?.cancel();
    if (!identical(_saved, _c.project)) {
      unawaited(widget.store.save(_c.project).catchError((_) {}));
    }
    _c.removeListener(_changed);
    _ticker.dispose();
    unawaited(_player?.dispose());
    final mix = _mixPath;
    if (mix != null) File(mix).parent.delete(recursive: true).ignore();
    _cache.dispose();
    _c.dispose();
    super.dispose();
  }

  // ── Saving ────────────────────────────────────────────────────────────

  void _changed() {
    if (_playing && !identical(_playingProject, _c.project)) _pause();
    if (identical(_saved, _c.project)) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 700), _save);
  }

  Future<void> _save() async {
    final project = _c.project;
    try {
      await widget.store.save(project);
      _saved = project;
    } catch (_) {
      if (mounted) _say(L.of(context).videoMakerSaveFailed);
    }
  }

  Future<void> _close() async {
    _pause();
    _saveTimer?.cancel();
    if (!identical(_saved, _c.project)) await _save();
    if (mounted) widget.onClose();
  }

  void _say(String text) {
    _noticeTimer?.cancel();
    setState(() => _notice = text);
    _noticeTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _notice = null);
    });
  }

  // ── Playing ───────────────────────────────────────────────────────────

  void _tick(Duration elapsed) {
    final at = _playFrom + elapsed.inMicroseconds / 1e6;
    if (at >= _c.duration) {
      _pause();
      _c.seek(_c.duration);
      return;
    }
    _c.seek(at);
  }

  void _pause() {
    if (!_playing) return;
    _ticker.stop();
    unawaited(_player?.pause().catchError((_) {}));
    if (mounted) setState(() => _playing = false);
  }

  Future<void> _togglePlay() async {
    if (_playing) {
      _pause();
      return;
    }
    if (_mixing || _c.duration <= 0) return;
    if (_c.playhead.value >= _c.duration - 0.05) _c.seek(0);
    final project = _c.project;
    final sound = await _prepareSound(project);
    if (!mounted || !identical(project, _c.project)) return;
    if (sound) {
      try {
        await (_player ??= AudioPlayer()).play(
          DeviceFileSource(_mixPath!),
          position:
              Duration(microseconds: (_c.playhead.value * 1e6).round()),
        );
      } catch (_) {
        // No sound device: the picture still plays.
      }
    }
    if (!mounted) return;
    _playFrom = _c.playhead.value;
    _playingProject = project;
    setState(() => _playing = true);
    unawaited(_ticker.start());
  }

  /// Makes sure the mixed sound of [project] is on disk. False when there is
  /// nothing to hear.
  Future<bool> _prepareSound(VideoProject project) async {
    final mix = AudioMix.of(project);
    if (mix == null) return false;
    if (mix.signature == _mixSignature && _mixPath != null) return true;
    setState(() => _mixing = true);
    try {
      await _player?.stop();
      final old = _mixPath;
      _mixPath = null;
      if (old != null) File(old).parent.delete(recursive: true).ignore();
      final dir = await Directory.systemTemp.createTemp('luma_vmix_');
      final path = '${dir.path}${Platform.pathSeparator}mix.wav';
      await renderAudioMix(mix, path);
      _mixPath = path;
      _mixSignature = mix.signature;
      return true;
    } on FfmpegException catch (e) {
      if (mounted) _say(e.message);
      return false;
    } catch (_) {
      return false;
    } finally {
      if (mounted) setState(() => _mixing = false);
    }
  }

  void _seek(double time) {
    _pause();
    _c.seek(time);
  }

  // ── Files ─────────────────────────────────────────────────────────────

  Future<void> _pickFiles() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowMultiple: true,
      allowedExtensions: const [
        ...MediaFile.imageExtensions,
        ...MediaFile.videoExtensions,
        ...MediaFile.audioExtensions,
      ],
    );
    if (result == null) return;
    await _import([
      for (final f in result.files)
        if (f.path != null) f.path!,
    ]);
  }

  Future<void> _import(List<String> paths) async {
    if (paths.isEmpty || _importing) return;
    final t = L.of(context);
    setState(() {
      _importing = true;
      _tab = LibraryTab.media;
    });
    final files = <MediaFile>[];
    final refused = <String>[];
    final ffmpeg = await Ffmpeg.available();
    for (final path in paths) {
      final kind = MediaFile.kindOf(path);
      if (kind == null) {
        refused.add(path.split(RegExp(r'[\\/]')).last);
      } else if (kind == MediaKind.image) {
        files.add(MediaFile(path: path, kind: kind));
      } else if (!ffmpeg) {
        refused.add(path.split(RegExp(r'[\\/]')).last);
      } else {
        final info = await Ffmpeg.probeVideo(path);
        if (info.durationSec <= 0) {
          refused.add(path.split(RegExp(r'[\\/]')).last);
          continue;
        }
        files.add(MediaFile(
          path: path,
          kind: kind,
          duration: info.durationSec,
          hasAudio: info.hasAudio,
        ));
      }
    }
    if (!mounted) return;
    setState(() => _importing = false);
    _c.addMedia(files);
    if (refused.isNotEmpty) _say(t.videoMakerCannotUse(refused.join(', ')));
  }

  Future<void> _export() async {
    _pause();
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => VideoExportDialog(
        project: _c.project,
        locale: _renderer.locale,
      ),
    );
  }

  // ── Keyboard ──────────────────────────────────────────────────────────

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (!_visible || event is KeyUpEvent) return KeyEventResult.ignored;
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused?.findAncestorWidgetOfExactType<EditableText>() != null) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    final command = keys.isControlPressed || keys.isMetaPressed;
    final key = event.logicalKey;
    const frame = 1 / 30;
    if (command) {
      if (key == LogicalKeyboardKey.keyZ) {
        keys.isShiftPressed ? _c.redo() : _c.undo();
      } else if (key == LogicalKeyboardKey.keyY) {
        _c.redo();
      } else if (key == LogicalKeyboardKey.keyD) {
        _c.duplicateSelected();
      } else {
        return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    }
    if (event is KeyRepeatEvent &&
        key != LogicalKeyboardKey.arrowLeft &&
        key != LogicalKeyboardKey.arrowRight) {
      return KeyEventResult.ignored;
    }
    switch (key) {
      case LogicalKeyboardKey.space:
        unawaited(_togglePlay());
      case LogicalKeyboardKey.delete || LogicalKeyboardKey.backspace:
        _c.removeSelected();
      case LogicalKeyboardKey.keyS:
        _c.split();
      case LogicalKeyboardKey.arrowLeft:
        _seek(_c.playhead.value - (keys.isShiftPressed ? 1 : frame));
      case LogicalKeyboardKey.arrowRight:
        _seek(_c.playhead.value + (keys.isShiftPressed ? 1 : frame));
      case LogicalKeyboardKey.home:
        _seek(0);
      case LogicalKeyboardKey.end:
        _seek(_c.duration);
      case LogicalKeyboardKey.escape:
        _c.select(null);
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // ── Building ──────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return FocusScope(
      autofocus: true,
      onKeyEvent: _key,
      child: DropTarget(
        enable: _visible,
        onDragEntered: (_) => setState(() => _dropping = true),
        onDragExited: (_) => setState(() => _dropping = false),
        onDragDone: (d) {
          setState(() => _dropping = false);
          unawaited(_import([
            for (final f in d.files)
              if (f is! DropItemDirectory && f.path.isNotEmpty) f.path,
          ]));
        },
        child: LayoutBuilder(
          builder: (context, box) {
            final timelineHeight = (box.maxHeight * 0.28).clamp(150.0, 250.0);
            if (!_zoomSet && box.maxWidth.isFinite) {
              _zoomSet = true;
              _zoom = _fitZoom(box.maxWidth);
            }
            return Stack(
              children: [
                Column(
                  children: [
                    _topBar(luma, box.maxWidth),
                    Expanded(child: _middle(luma, box.maxWidth)),
                    _toolbar(luma, box.maxWidth),
                    SizedBox(
                      height: timelineHeight,
                      child: VideoTimeline(
                        controller: _c,
                        cache: _cache,
                        renderer: _renderer,
                        zoom: _zoom,
                        onZoom: (z) => setState(() => _zoom = z),
                        onSeek: _seek,
                      ),
                    ),
                  ],
                ),
                if (_dropping)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ColoredBox(
                        color: luma.background.withValues(alpha: 0.85),
                        child: Center(
                          child: Text(
                            L.of(context).videoMakerDropFiles,
                            style: TextStyle(
                              color: luma.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_notice != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: timelineHeight + 62,
                    child: Center(child: _Notice(_notice!)),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  double _fitZoom(double width) {
    final seconds = math.max(5.0, _c.duration);
    return ((width - 80) / seconds)
        .clamp(VideoTimeline.minZoom, 90.0)
        .toDouble();
  }

  Widget _topBar(LumaPalette luma, double width) {
    final t = L.of(context);
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: luma.border)),
      ),
      child: Row(
        children: [
          VmIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: t.commonBack,
            onTap: _close,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: ListenableBuilder(
                  listenable: _c,
                  builder: (context, _) => VmTextField(
                    value: _c.project.name,
                    dense: true,
                    onChanged: (v) => _c.apply(
                      _c.project.copyWith(name: v),
                      mergeKey: 'name',
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          ListenableBuilder(
            listenable: _c,
            builder: (context, _) => PopupMenuButton<VideoAspect>(
              tooltip: t.videoMakerShape,
              color: luma.surface,
              onSelected: (v) {
                if (v != _c.project.aspect) {
                  _c.apply(_c.project.copyWith(aspect: v));
                }
              },
              itemBuilder: (_) => [
                for (final v in VideoAspect.values)
                  PopupMenuItem(
                    value: v,
                    child: Row(
                      children: [
                        Icon(aspectIcon(v),
                            size: 18, color: luma.textSecondary),
                        const SizedBox(width: 10),
                        Text(
                          '${aspectName(t, v)} ${v.label}',
                          style: TextStyle(
                              color: luma.textPrimary, fontSize: 13.5),
                        ),
                      ],
                    ),
                  ),
              ],
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(aspectIcon(_c.project.aspect),
                        size: 18, color: luma.textSecondary),
                    const SizedBox(width: 8),
                    Text(
                      _c.project.aspect.label,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Icon(Icons.expand_more_rounded,
                        size: 18, color: luma.textMuted),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          ListenableBuilder(
            listenable: _c,
            builder: (context, _) => VmButton(
              label: t.commonExport,
              icon: Icons.ios_share_rounded,
              primary: true,
              onTap: _c.duration > 0 ? _export : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _middle(LumaPalette luma, double width) {
    final side = width > 1250 ? 296.0 : (width > 980 ? 252.0 : 224.0);
    final line = BorderSide(color: luma.border);
    final inspector = InspectorPanel(controller: _c, cache: _cache);
    final library = LibraryPanel(
      controller: _c,
      cache: _cache,
      renderer: _renderer,
      tab: _tab,
      importing: _importing,
      onImport: _pickFiles,
    );
    final stage = Padding(
      padding: const EdgeInsets.all(16),
      child: PreviewStage(
        controller: _c,
        renderer: _renderer,
        repaint: _repaint,
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _tabs(luma),
        if (width > 820) ...[
          Container(
            width: side,
            decoration: BoxDecoration(border: Border(right: line)),
            child: library,
          ),
          Expanded(child: stage),
          Container(
            width: side,
            decoration: BoxDecoration(border: Border(left: line)),
            child: inspector,
          ),
        ] else ...[
          Container(
            width: side,
            decoration: BoxDecoration(border: Border(right: line)),
            child: ListenableBuilder(
              listenable: _c,
              builder: (context, _) =>
                  _c.selectedId == null ? library : inspector,
            ),
          ),
          Expanded(child: stage),
        ],
      ],
    );
  }

  Widget _tabs(LumaPalette luma) {
    final t = L.of(context);
    Widget tab(LibraryTab value, IconData icon, String label) {
      final on = _tab == value;
      return Semantics(
        button: true,
        selected: on,
        label: label,
        excludeSemantics: true,
        child: InkWell(
          onTap: () {
            setState(() => _tab = value);
            if (MediaQuery.sizeOf(context).width < 900) _c.select(null);
          },
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 64,
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              color: on ? luma.accentSubtle : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Icon(icon, size: 21, color: on ? luma.accent : luma.textSecondary),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: on ? luma.accent : luma.textSecondary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      width: 76,
      padding: const EdgeInsets.fromLTRB(6, 12, 6, 0),
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: luma.border)),
      ),
      child: SingleChildScrollView(
        child: Column(
          children: [
            tab(LibraryTab.media, Icons.perm_media_outlined,
                t.videoMakerTabMedia),
            const SizedBox(height: 6),
            tab(LibraryTab.modules, Icons.auto_awesome_rounded,
                t.videoMakerTabModules),
            const SizedBox(height: 6),
            tab(LibraryTab.text, Icons.title_rounded, t.videoMakerTabText),
          ],
        ),
      ),
    );
  }

  Widget _toolbar(LumaPalette luma, double width) {
    final t = L.of(context);
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        border: Border.symmetric(
          horizontal: BorderSide(color: luma.border),
        ),
      ),
      child: ListenableBuilder(
        listenable: Listenable.merge([_c, _c.playhead]),
        builder: (context, _) {
          final selected = _c.selectedId != null;
          return Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      VmIconButton(
                        icon: Icons.undo_rounded,
                        tooltip: t.commonUndo,
                        onTap: _c.canUndo ? _c.undo : null,
                      ),
                      VmIconButton(
                        icon: Icons.redo_rounded,
                        tooltip: t.commonRedo,
                        onTap: _c.canRedo ? _c.redo : null,
                      ),
                      const SizedBox(width: 8),
                      VmIconButton(
                        icon: Icons.content_cut_rounded,
                        tooltip: '${t.videoMakerSplit} (S)',
                        onTap: _c.canSplit ? _c.split : null,
                      ),
                      VmIconButton(
                        icon: Icons.copy_rounded,
                        tooltip: '${t.videoMakerDuplicate} (Ctrl+D)',
                        onTap: selected ? _c.duplicateSelected : null,
                      ),
                      VmIconButton(
                        icon: Icons.delete_outline_rounded,
                        tooltip: t.commonDelete,
                        onTap: selected ? _c.removeSelected : null,
                      ),
                    ],
                  ),
                ),
              ),
              VmIconButton(
                icon: Icons.skip_previous_rounded,
                tooltip: t.videoMakerToStart,
                onTap: () => _seek(0),
              ),
              const SizedBox(width: 4),
              Tooltip(
                message: _playing ? t.commonPause : t.videoMakerPlay,
                child: Material(
                  color: luma.accent,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    hoverColor: luma.accentHover,
                    onTap: _togglePlay,
                    child: SizedBox.square(
                      dimension: 38,
                      child: _mixing
                          ? Padding(
                              padding: const EdgeInsets.all(10),
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                valueColor:
                                    AlwaysStoppedAnimation(luma.onAccent),
                              ),
                            )
                          : Icon(
                              _playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: luma.onAccent,
                              size: 24,
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text.rich(
                TextSpan(
                  text: clockLabel(_c.playhead.value),
                  style: TextStyle(color: luma.textPrimary),
                  children: [
                    TextSpan(
                      text: ' / ${clockLabel(_c.duration)}',
                      style: TextStyle(color: luma.textMuted),
                    ),
                  ],
                ),
                style: const TextStyle(
                  fontSize: 13,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              Expanded(
                child: width < 780
                    ? const SizedBox.shrink()
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          VmIconButton(
                            icon: Icons.fit_screen_rounded,
                            tooltip: t.videoMakerZoomFit,
                            onTap: () =>
                                setState(() => _zoom = _fitZoom(width)),
                          ),
                          Icon(Icons.zoom_out_rounded,
                              size: 17, color: luma.textMuted),
                          SizedBox(
                            width: 130,
                            child: SliderTheme(
                              data: SliderThemeData(
                                trackHeight: 3,
                                activeTrackColor: luma.accent,
                                inactiveTrackColor: luma.border,
                                thumbColor: luma.accent,
                                overlayColor: luma.accentSubtle,
                                thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 6),
                                overlayShape: const RoundSliderOverlayShape(
                                    overlayRadius: 12),
                              ),
                              child: Slider(
                                value: math.log(_zoom),
                                min: math.log(VideoTimeline.minZoom),
                                max: math.log(VideoTimeline.maxZoom),
                                semanticFormatterCallback: (_) =>
                                    t.videoMakerZoom,
                                onChanged: (v) =>
                                    setState(() => _zoom = math.exp(v)),
                              ),
                            ),
                          ),
                          Icon(Icons.zoom_in_rounded,
                              size: 17, color: luma.textMuted),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      constraints: const BoxConstraints(maxWidth: 460),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      decoration: BoxDecoration(
        color: luma.surfaceHover,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: luma.border),
      ),
      child: Text(
        text,
        style: TextStyle(color: luma.textPrimary, fontSize: 13),
      ),
    );
  }
}
