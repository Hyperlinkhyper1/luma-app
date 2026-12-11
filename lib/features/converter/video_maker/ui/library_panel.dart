import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import '../model/video_editor_controller.dart';
import '../model/video_project.dart';
import '../modules/video_module.dart';
import '../render/frame_renderer.dart';
import '../render/media_cache.dart';
import 'editor_widgets.dart';

/// Something that can be dragged out of the library onto the timeline.
sealed class LibraryItem {
  const LibraryItem();
}

class LibraryModule extends LibraryItem {
  const LibraryModule(this.module);
  final VideoModule module;
}

class LibraryMedia extends LibraryItem {
  const LibraryMedia(this.file);
  final MediaFile file;
}

/// A clip for [file], or null when it only makes sound.
TrackClip? clipForMedia(MediaFile file, {ClipTransition? transition}) =>
    switch (file.kind) {
      MediaKind.image => ImageClip(
          id: newVideoId('clip'),
          duration: 4,
          path: file.path,
          transition: transition ?? ClipTransition.none,
        ),
      MediaKind.video => VideoClip(
          id: newVideoId('clip'),
          duration: file.duration > kMinItemSeconds ? file.duration : 4,
          sourceDuration: file.duration > kMinItemSeconds ? file.duration : 4,
          path: file.path,
          hasAudio: file.hasAudio,
          transition: transition ?? ClipTransition.none,
        ),
      MediaKind.audio => null,
    };

/// Puts [item] in the video: at [index] on the main track, or for sound, at
/// [time].
void addLibraryItem(
  VideoEditorController controller,
  L t,
  LibraryItem item, {
  int? index,
  double? time,
}) {
  final at = index ?? controller.insertIndex;
  final transition = at == 0 ? ClipTransition.none : ClipTransition.rise;
  switch (item) {
    case LibraryModule(:final module):
      controller.addClip(module.toClip(t, transition: transition), index: at);
    case LibraryMedia(:final file):
      final clip = clipForMedia(
        file,
        transition: at == 0 ? null : ClipTransition.fade,
      );
      if (clip == null) {
        controller.addAudio(file, at: time);
      } else {
        controller.addClip(clip, index: at);
      }
  }
}

enum LibraryTab { media, modules, text }

/// The left side of the editor: what can go into the video.
class LibraryPanel extends StatelessWidget {
  const LibraryPanel({
    super.key,
    required this.controller,
    required this.cache,
    required this.renderer,
    required this.tab,
    required this.importing,
    required this.onImport,
  });

  final VideoEditorController controller;
  final MediaCache cache;
  final FrameRenderer renderer;
  final LibraryTab tab;
  final bool importing;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) => switch (tab) {
        LibraryTab.media => _MediaTab(
            controller: controller,
            cache: cache,
            importing: importing,
            onImport: onImport,
          ),
        LibraryTab.modules => _ModulesTab(
            controller: controller,
            renderer: renderer,
          ),
        LibraryTab.text => _TextTab(controller: controller),
      };
}

class _PanelScroll extends StatelessWidget {
  const _PanelScroll({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
      children: [
        Text(
          title,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        ...children,
      ],
    );
  }
}

/// Lays cards out in columns wide enough to read.
class _CardGrid extends StatelessWidget {
  const _CardGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          const gap = 10.0;
          final columns = (constraints.maxWidth / 104).floor().clamp(1, 4);
          final width =
              (constraints.maxWidth - gap * (columns - 1)) / columns;
          return Wrap(
            spacing: gap,
            runSpacing: 12,
            children: [
              for (final c in children) SizedBox(width: width, child: c),
            ],
          );
        },
      );
}

class _LibraryDraggable extends StatelessWidget {
  const _LibraryDraggable({
    super.key,
    required this.item,
    required this.label,
    required this.child,
  });

  final LibraryItem item;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Draggable<LibraryItem>(
      data: item,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Material(
        color: Colors.transparent,
        child: FractionalTranslation(
          translation: const Offset(-0.5, -1.2),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: luma.accent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: luma.onAccent,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
      child: child,
    );
  }
}

// ── Modules ─────────────────────────────────────────────────────────────

class _ModulesTab extends StatelessWidget {
  const _ModulesTab({required this.controller, required this.renderer});

  final VideoEditorController controller;
  final FrameRenderer renderer;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _PanelScroll(
        title: t.videoMakerTabModules,
        children: [
          for (final preset in kVideoPresets) ...[
            VmLabel(preset.name(t), top: 10),
            _CardGrid(children: [
              for (final m in preset.modules)
                _LibraryDraggable(
                  item: LibraryModule(m),
                  label: m.name(t),
                  child: ModuleCard(
                    module: m,
                    renderer: renderer,
                    aspect: controller.project.aspect,
                    onTap: () => addLibraryItem(controller, t, LibraryModule(m)),
                  ),
                ),
            ]),
          ],
        ],
      ),
    );
  }
}

/// A module's picture and name. It plays while the pointer is on it.
class ModuleCard extends StatefulWidget {
  const ModuleCard({
    super.key,
    required this.module,
    required this.renderer,
    required this.aspect,
    required this.onTap,
    this.showName = true,
  });

  final VideoModule module;
  final FrameRenderer renderer;
  final VideoAspect aspect;
  final VoidCallback? onTap;
  final bool showName;

  @override
  State<ModuleCard> createState() => _ModuleCardState();
}

class _ModuleCardState extends State<ModuleCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _play = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (widget.module.seconds * 1000).round()),
  );
  late Map<String, String> _values;
  bool _hovering = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _values = widget.module.initialValues(L.of(context));
  }

  @override
  void dispose() {
    _play.dispose();
    super.dispose();
  }

  void _hover(bool on) {
    setState(() => _hovering = on);
    on ? _play.repeat() : _play.stop();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final name = widget.module.name(L.of(context));
    return MouseRegion(
      onEnter: (_) => _hover(true),
      onExit: (_) => _hover(false),
      child: Semantics(
        button: widget.onTap != null,
        label: name,
        excludeSemantics: true,
        onTap: widget.onTap,
        child: InkWell(
          onTap: widget.onTap,
          mouseCursor: widget.onTap == null
              ? MouseCursor.defer
              : SystemMouseCursors.click,
          hoverColor: Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: widget.aspect.ratio,
                child: Container(
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _hovering ? luma.accent : luma.border,
                      width: _hovering ? 2 : 1,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _ModulePainter(
                          module: widget.module,
                          renderer: widget.renderer,
                          values: _values,
                          play: _play,
                          playing: _hovering,
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.showName) ...[
                const SizedBox(height: 5),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: luma.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ModulePainter extends CustomPainter {
  _ModulePainter({
    required this.module,
    required this.renderer,
    required this.values,
    required this.play,
    required this.playing,
  }) : super(repaint: play);

  final VideoModule module;
  final FrameRenderer renderer;
  final Map<String, String> values;
  final Animation<double> play;
  final bool playing;

  @override
  void paint(Canvas canvas, Size size) => renderer.paintModule(
        canvas,
        size,
        module,
        paletteId: module.palette,
        values: values,
        t: playing ? play.value * module.seconds : module.poster,
        duration: module.seconds,
      );

  @override
  bool shouldRepaint(_ModulePainter old) =>
      old.playing != playing ||
      old.values != values ||
      old.module != module ||
      old.renderer != renderer;
}

// ── Media ───────────────────────────────────────────────────────────────

class _MediaTab extends StatelessWidget {
  const _MediaTab({
    required this.controller,
    required this.cache,
    required this.importing,
    required this.onImport,
  });

  final VideoEditorController controller;
  final MediaCache cache;
  final bool importing;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return ListenableBuilder(
      listenable: Listenable.merge([controller, cache]),
      builder: (context, _) {
        final media = controller.project.media;
        return _PanelScroll(
          title: t.videoMakerTabMedia,
          children: [
            const SizedBox(height: 12),
            VmButton(
              label: importing ? t.commonLoading : t.videoMakerAddFiles,
              icon: Icons.add_rounded,
              expand: true,
              onTap: importing ? null : onImport,
            ),
            const SizedBox(height: 14),
            if (media.isEmpty)
              Text(
                t.videoMakerMediaEmpty,
                style: TextStyle(
                  color: luma.textMuted,
                  fontSize: 12.5,
                  height: 1.45,
                ),
              )
            else
              _CardGrid(children: [
                for (final f in media)
                  _LibraryDraggable(
                    key: ValueKey(f.path),
                    item: LibraryMedia(f),
                    label: f.name,
                    child: _MediaCard(
                      file: f,
                      cache: cache,
                      onTap: () =>
                          addLibraryItem(controller, t, LibraryMedia(f),
                              time: controller.playhead.value),
                      onOverlay: f.kind == MediaKind.image
                          ? () => controller.addOverlay(OverlayItem(
                                id: newVideoId('over'),
                                start: controller.playhead.value,
                                duration: 3,
                                size: 0.4,
                                path: f.path,
                              ))
                          : null,
                      onRemove: () => controller.removeMedia(f.path),
                    ),
                  ),
              ]),
          ],
        );
      },
    );
  }
}

class _MediaCard extends StatefulWidget {
  const _MediaCard({
    required this.file,
    required this.cache,
    required this.onTap,
    required this.onOverlay,
    required this.onRemove,
  });

  final MediaFile file;
  final MediaCache cache;
  final VoidCallback onTap;
  final VoidCallback? onOverlay;
  final VoidCallback onRemove;

  @override
  State<_MediaCard> createState() => _MediaCardState();
}

class _MediaCardState extends State<_MediaCard> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final f = widget.file;
    final image = switch (f.kind) {
      MediaKind.image => widget.cache.picture(f.path),
      MediaKind.video => widget.cache.videoFrame(
          VideoClip(
            id: 'thumb',
            path: f.path,
            duration: f.duration,
            sourceDuration: f.duration,
          ),
          0,
        ),
      MediaKind.audio => null,
    };
    final missing = widget.cache.missing.contains(f.path);
    final progress = widget.cache.progressOf(f.path);
    final icon = missing
        ? Icons.broken_image_outlined
        : switch (f.kind) {
            MediaKind.image => Icons.image_outlined,
            MediaKind.video => Icons.movie_outlined,
            MediaKind.audio => Icons.music_note_rounded,
          };
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: Tooltip(
        message: missing ? t.videoMakerFileMissing : f.name,
        waitDuration: const Duration(milliseconds: 600),
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(10),
          hoverColor: Colors.transparent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1.25,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: luma.surfaceHover,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: _hovering ? luma.accent : luma.border),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (image != null)
                        RawImage(image: image, fit: BoxFit.cover)
                      else
                        Icon(icon,
                            color: missing ? luma.danger : luma.accent,
                            size: 26),
                      if (f.duration > 0)
                        Positioned(
                          left: 5,
                          bottom: 5,
                          child: _Tag(clockLabel(f.duration)),
                        ),
                      if (progress != null)
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: LinearProgressIndicator(
                            value: progress == 0 ? null : progress,
                            minHeight: 3,
                            backgroundColor: Colors.black38,
                            valueColor: AlwaysStoppedAnimation(luma.accent),
                          ),
                        ),
                      if (_hovering)
                        Positioned(
                          top: 4,
                          right: 4,
                          child: Row(
                            children: [
                              if (widget.onOverlay != null) ...[
                                _CornerButton(
                                  icon: Icons.layers_rounded,
                                  tooltip: t.videoMakerAddOnTop,
                                  onTap: widget.onOverlay!,
                                ),
                                const SizedBox(width: 4),
                              ],
                              _CornerButton(
                                icon: Icons.close_rounded,
                                tooltip: t.commonRemove,
                                onTap: widget.onRemove,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                f.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: luma.textSecondary, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xB3000000),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(
          text,
          style: const TextStyle(color: Colors.white, fontSize: 10.5),
        ),
      );
}

class _CornerButton extends StatelessWidget {
  const _CornerButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: const Color(0xCC000000),
          borderRadius: BorderRadius.circular(7),
          child: InkWell(
            borderRadius: BorderRadius.circular(7),
            onTap: onTap,
            child: SizedBox.square(
              dimension: 26,
              child: Icon(icon, size: 15, color: Colors.white),
            ),
          ),
        ),
      );
}

// ── Text ────────────────────────────────────────────────────────────────

class _TextTab extends StatelessWidget {
  const _TextTab({required this.controller});

  final VideoEditorController controller;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final styles = <(String, OverlayItem)>[
      (
        t.videoMakerTextHeadline,
        _item(size: 0.14, look: TextLook.plain, y: 0.4),
      ),
      (
        t.videoMakerTextBoxed,
        _item(size: 0.08, look: TextLook.box, color: 0xFFD4FF3F),
      ),
      (
        t.videoMakerTextOutline,
        _item(size: 0.12, look: TextLook.outline, color: 0xFFFFFFFF),
      ),
      (
        t.videoMakerTextCaption,
        _item(
          size: 0.055,
          font: 'sans',
          y: 0.86,
          animation: OverlayAnimation.fade,
        ),
      ),
      (
        t.videoMakerTextTyped,
        _item(
          size: 0.09,
          font: 'serif',
          animation: OverlayAnimation.typewriter,
        ),
      ),
    ];
    return _PanelScroll(
      title: t.videoMakerTabText,
      children: [
        const SizedBox(height: 12),
        for (final (name, style) in styles)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: const Color(0xFF1B1822),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: luma.border),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => controller.addOverlay(style.copyWith(
                  id: newVideoId('over'),
                  start: controller.playhead.value,
                  text: name,
                )),
                child: SizedBox(
                  height: 66,
                  child: CustomPaint(
                    painter: _TextStylePainter(style.copyWith(
                      text: name,
                      y: 0.5,
                    )),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  static OverlayItem _item({
    required double size,
    TextLook look = TextLook.plain,
    int color = 0xFFFFFFFF,
    String font = 'heavy',
    double y = 0.5,
    OverlayAnimation animation = OverlayAnimation.pop,
  }) =>
      OverlayItem(
        id: '',
        start: 0,
        duration: 3,
        size: size,
        look: look,
        color: color,
        font: font,
        y: y,
        animation: animation,
      );
}

class _TextStylePainter extends CustomPainter {
  _TextStylePainter(this.item);
  final OverlayItem item;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRRect(RRect.fromRectAndRadius(
        Offset.zero & size, const Radius.circular(10)));
    const renderer = FrameRenderer(source: NoPictures());
    renderer.paintOverlay(
      canvas,
      size,
      item.copyWith(size: 0.34, animation: OverlayAnimation.none),
      1,
    );
  }

  @override
  bool shouldRepaint(_TextStylePainter old) => old.item.text != item.text;
}
