import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import '../../converter_widgets.dart';
import '../model/video_project.dart';
import '../model/video_project_store.dart';
import '../modules/video_module.dart';
import '../render/frame_renderer.dart';
import '../render/media_cache.dart';
import 'editor_widgets.dart';
import 'inspector_panel.dart';
import 'library_panel.dart';
import 'video_editor.dart';

/// The video maker: start a video from a preset or an empty one, or carry on
/// with one made before.
class VideoMakerView extends StatefulWidget {
  const VideoMakerView({super.key, required this.onBack, this.store});

  final VoidCallback onBack;
  final VideoProjectStore? store;

  @override
  State<VideoMakerView> createState() => _VideoMakerViewState();
}

class _VideoMakerViewState extends State<VideoMakerView> {
  late final VideoProjectStore _store = widget.store ?? VideoProjectStore();
  final MediaCache _cache = MediaCache();
  List<VideoProject> _projects = const [];
  VideoAspect _aspect = VideoAspect.portrait;
  VideoProject? _open;
  LibraryTab _tab = LibraryTab.modules;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _cache.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await _store.list();
      if (mounted) setState(() => _projects = list);
    } catch (_) {
      // Nothing saved yet, or the folder cannot be read: start fresh.
    }
  }

  void _start(L t, VideoPreset? preset) {
    setState(() {
      _tab = preset == null ? LibraryTab.media : LibraryTab.modules;
      _open = VideoProject.create(
        name: preset?.name(t) ?? t.videoMakerNewVideo,
        aspect: _aspect,
        clips: preset?.starterClips(t) ?? const [],
      );
    });
  }

  Future<void> _delete(L t, VideoProject project) async {
    final luma = context.luma;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: luma.surface,
        title: Text(
          t.videoMakerDeleteTitle,
          style: TextStyle(color: luma.textPrimary, fontSize: 18),
        ),
        content: Text(
          t.videoMakerDeleteBody(project.name),
          style: TextStyle(color: luma.textSecondary, fontSize: 14),
        ),
        actions: [
          VmButton(
            label: t.commonCancel,
            onTap: () => Navigator.of(context).pop(false),
          ),
          VmButton(
            label: t.commonDelete,
            danger: true,
            onTap: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (sure != true) return;
    await _store.delete(project.id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final open = _open;
    if (open != null) {
      return VideoEditor(
        key: ValueKey(open.id),
        project: open,
        store: _store,
        startTab: _tab,
        onClose: () {
          setState(() => _open = null);
          unawaited(_load());
        },
      );
    }
    final t = L.of(context);
    final renderer = FrameRenderer(
      source: _cache,
      locale: Localizations.localeOf(context).languageCode,
    );
    return ToolScaffold(
      icon: Icons.video_call_outlined,
      title: t.videoMakerTitle,
      subtitle: t.videoMakerSubtitle,
      onBack: widget.onBack,
      children: [
        VmLabel(t.videoMakerShape, top: 0),
        VmChoice<VideoAspect>(
          options: VideoAspect.values,
          selected: _aspect,
          icon: aspectIcon,
          label: (v) => '${aspectName(t, v)} ${v.label}',
          onSelect: (v) => setState(() => _aspect = v),
        ),
        const SizedBox(height: 20),
        for (final preset in kVideoPresets) ...[
          _PresetCard(
            preset: preset,
            renderer: renderer,
            onTap: () => _start(t, preset),
          ),
          const SizedBox(height: 12),
        ],
        _BlankCard(onTap: () => _start(t, null)),
        if (_projects.isNotEmpty) ...[
          VmLabel(t.videoMakerYourVideos, top: 28),
          for (final p in _projects)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ProjectRow(
                project: p,
                renderer: renderer,
                cache: _cache,
                onOpen: () => setState(() {
                  _tab = LibraryTab.modules;
                  _open = p;
                }),
                onDelete: () => _delete(t, p),
              ),
            ),
        ],
      ],
    );
  }
}

const _posterHeight = 208.0;

class _PresetCard extends StatefulWidget {
  const _PresetCard({
    required this.preset,
    required this.renderer,
    required this.onTap,
  });

  final VideoPreset preset;
  final FrameRenderer renderer;
  final VoidCallback onTap;

  @override
  State<_PresetCard> createState() => _PresetCardState();
}

class _PresetCardState extends State<_PresetCard> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final preset = widget.preset;
    return Semantics(
      button: true,
      label: '${preset.name(t)}. ${preset.description(t)}',
      excludeSemantics: true,
      onTap: widget.onTap,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovering = true),
        onExit: (_) => setState(() => _hovering = false),
        child: Material(
          color: _hovering ? luma.surfaceHover : luma.surface,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: _hovering ? luma.accent : luma.border),
          ),
          child: InkWell(
            onTap: widget.onTap,
            hoverColor: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: _posterHeight,
                    child: LayoutBuilder(
                      builder: (context, box) {
                        const gap = 10.0;
                        final width = _posterHeight * VideoAspect.portrait.ratio;
                        final fits = ((box.maxWidth + gap) / (width + gap))
                            .floor()
                            .clamp(1, preset.starter.length);
                        return Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            for (final id in preset.starter.take(fits))
                              SizedBox(
                                width: math.min(width, box.maxWidth),
                                child: ModuleCard(
                                  module: moduleById(id)!,
                                  renderer: widget.renderer,
                                  aspect: VideoAspect.portrait,
                                  showName: false,
                                  onTap: widget.onTap,
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Icon(preset.icon, size: 20, color: luma.accent),
                      const SizedBox(width: 9),
                      Text(
                        preset.name(t),
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    preset.description(t),
                    style: TextStyle(
                      color: luma.textSecondary,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BlankCard extends StatelessWidget {
  const _BlankCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Material(
      color: luma.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: luma.border),
      ),
      child: InkWell(
        onTap: onTap,
        hoverColor: luma.surfaceHover,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Icon(Icons.add_rounded, size: 22, color: luma.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.videoMakerBlank,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      t.videoMakerBlankBody,
                      style:
                          TextStyle(color: luma.textSecondary, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProjectRow extends StatelessWidget {
  const _ProjectRow({
    required this.project,
    required this.renderer,
    required this.cache,
    required this.onOpen,
    required this.onDelete,
  });

  final VideoProject project;
  final FrameRenderer renderer;
  final MediaCache cache;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    return Material(
      color: luma.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: luma.border),
      ),
      child: InkWell(
        onTap: onOpen,
        hoverColor: luma.surfaceHover,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              SizedBox(
                width: 78,
                height: 60,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _PosterPainter(project, renderer, cache),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      project.name.isEmpty ? t.commonUntitled : project.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${clockLabel(project.duration)} · '
                      '${project.aspect.label} · '
                      '${DateFormat.yMMMd(locale).format(project.updatedAt)}',
                      style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              VmIconButton(
                icon: Icons.delete_outline_rounded,
                tooltip: t.commonDelete,
                onTap: onDelete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PosterPainter extends CustomPainter {
  _PosterPainter(this.project, this.renderer, MediaCache cache)
      : super(repaint: cache);

  final VideoProject project;
  final FrameRenderer renderer;

  @override
  void paint(Canvas canvas, Size size) {
    final first = project.clips.firstOrNull;
    final poster = first is ModuleClip
        ? moduleById(first.moduleId)?.poster ?? 1.0
        : 0.2;
    final ratio = project.aspect.ratio;
    final full = size.width / size.height > ratio
        ? Size(size.width, size.width / ratio)
        : Size(size.height * ratio, size.height);
    canvas.clipRect(Offset.zero & size);
    canvas.translate(
        (size.width - full.width) / 2, (size.height - full.height) / 2);
    renderer.paint(
        canvas, full, project, math.min(poster, project.duration * 0.5));
  }

  @override
  bool shouldRepaint(_PosterPainter old) =>
      old.project != project || old.renderer != renderer;
}
