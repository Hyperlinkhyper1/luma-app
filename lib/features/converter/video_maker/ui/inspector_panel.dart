import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import '../model/video_editor_controller.dart';
import '../model/video_project.dart';
import '../modules/video_module.dart';
import '../render/media_cache.dart';
import '../render/scene_kit.dart';
import 'editor_widgets.dart';

String transitionName(L t, ClipTransition v) => switch (v) {
      ClipTransition.none => t.commonNone,
      ClipTransition.fade => t.videoMakerTransFade,
      ClipTransition.push => t.videoMakerTransPush,
      ClipTransition.rise => t.videoMakerTransRise,
      ClipTransition.zoom => t.videoMakerTransZoom,
      ClipTransition.circle => t.videoMakerTransCircle,
      ClipTransition.stripes => t.videoMakerTransStripes,
    };

String aspectName(L t, VideoAspect v) => switch (v) {
      VideoAspect.portrait => t.videoMakerAspectPortrait,
      VideoAspect.landscape => t.videoMakerAspectLandscape,
      VideoAspect.square => t.videoMakerAspectSquare,
      VideoAspect.social => t.videoMakerAspectSocial,
    };

IconData aspectIcon(VideoAspect v) => switch (v) {
      VideoAspect.portrait => Icons.crop_portrait_rounded,
      VideoAspect.landscape => Icons.crop_16_9_rounded,
      VideoAspect.square => Icons.crop_square_rounded,
      VideoAspect.social => Icons.crop_5_4_rounded,
    };

String clipName(L t, TrackClip clip) => switch (clip) {
      ModuleClip() => moduleById(clip.moduleId)?.name(t) ?? clip.moduleId,
      ImageClip() => clip.path.split(RegExp(r'[\\/]')).last,
      VideoClip() => clip.path.split(RegExp(r'[\\/]')).last,
    };

String _motionName(L t, ImageMotion v) => switch (v) {
      ImageMotion.none => t.commonNone,
      ImageMotion.zoomIn => t.videoMakerMotionZoomIn,
      ImageMotion.zoomOut => t.videoMakerMotionZoomOut,
      ImageMotion.panLeft => t.videoMakerMotionLeft,
      ImageMotion.panRight => t.videoMakerMotionRight,
    };

String _animationName(L t, OverlayAnimation v) => switch (v) {
      OverlayAnimation.none => t.commonNone,
      OverlayAnimation.fade => t.videoMakerTransFade,
      OverlayAnimation.pop => t.videoMakerAnimPop,
      OverlayAnimation.slide => t.videoMakerTransRise,
      OverlayAnimation.typewriter => t.videoMakerTextTyped,
    };

String _lookName(L t, TextLook v) => switch (v) {
      TextLook.plain => t.videoMakerLookPlain,
      TextLook.box => t.videoMakerTextBoxed,
      TextLook.outline => t.videoMakerTextOutline,
    };

String _fontName(L t, String id) => switch (id) {
      'heavy' => t.videoMakerFontHeavy,
      'sans' => t.videoMakerFontSans,
      'impact' => t.videoMakerFontTall,
      'serif' => t.videoMakerFontSerif,
      _ => t.videoMakerFontPixel,
    };

const _textColors = [
  0xFFFFFFFF, 0xFF141014, 0xFFD4FF3F, 0xFFFFD02E, 0xFFFF4A26, //
  0xFFFF4D9D, 0xFFFF9EE2, 0xFF6B3DFF, 0xFF2B55FF, 0xFF62FF92,
];

String _seconds(double v) => '${v.toStringAsFixed(1)} s';
String _percent(double v) => '${(v * 100).round()}%';

/// The right side of the editor: everything about what is selected.
class InspectorPanel extends StatefulWidget {
  const InspectorPanel({
    super.key,
    required this.controller,
    required this.cache,
  });

  final VideoEditorController controller;
  final MediaCache cache;

  @override
  State<InspectorPanel> createState() => _InspectorPanelState();
}

class _InspectorPanelState extends State<InspectorPanel> {
  final Map<String, FocusNode> _focus = {};

  VideoEditorController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.focusedField.addListener(_jumpToField);
  }

  @override
  void dispose() {
    _c.focusedField.removeListener(_jumpToField);
    for (final n in _focus.values) {
      n.dispose();
    }
    super.dispose();
  }

  FocusNode _node(String field) => _focus.putIfAbsent(field, FocusNode.new);

  /// The user clicked a field in the preview: show it here, ready to type.
  /// Waits a frame, since the click may have just selected its clip.
  void _jumpToField() {
    final field = _c.focusedField.value?.$1;
    if (field == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final clip = _c.clipById(_c.selectedId);
      if (clip is! ModuleClip) return;
      if (moduleById(clip.moduleId)?.isPicture(field) ?? false) {
        _pickModulePicture(clip.id, field);
        return;
      }
      final node = _focus[field];
      final target = node?.context;
      if (node == null || target == null) return;
      node.requestFocus();
      Scrollable.ensureVisible(
        target,
        alignment: 0.3,
        duration: const Duration(milliseconds: 200),
      );
    });
  }

  Future<String?> _pickPicture() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: MediaFile.imageExtensions,
    );
    return result?.files.firstOrNull?.path;
  }

  Future<void> _pickModulePicture(String clipId, String field) async {
    final path = await _pickPicture();
    if (path != null && mounted) _c.setModuleValue(clipId, field, path);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_c, widget.cache]),
      builder: (context, _) {
        final id = _c.selectedId;
        final clip = _c.clipById(id);
        final overlay = _c.overlayById(id);
        final audio = _c.audioById(id);
        final t = L.of(context);
        final List<Widget> children;
        if (clip != null) {
          children = [
            ..._header(clipName(t, clip)),
            ...switch (clip) {
              ModuleClip() => _module(t, clip),
              ImageClip() => _image(t, clip),
              VideoClip() => _video(t, clip),
            },
            ..._clipShared(t, clip),
          ];
        } else if (overlay != null) {
          children = overlay.isText
              ? _textOverlay(t, overlay)
              : _pictureOverlay(t, overlay);
        } else if (audio != null) {
          children = _audio(t, audio);
        } else {
          children = _project(t);
        }
        return SingleChildScrollView(
          key: ValueKey(id),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        );
      },
    );
  }

  List<Widget> _header(String title) {
    final luma = context.luma;
    final t = L.of(context);
    return [
      Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          VmIconButton(
            icon: Icons.copy_rounded,
            tooltip: t.videoMakerDuplicate,
            onTap: _c.duplicateSelected,
          ),
          VmIconButton(
            icon: Icons.delete_outline_rounded,
            tooltip: t.commonDelete,
            danger: true,
            onTap: _c.removeSelected,
          ),
        ],
      ),
    ];
  }

  // ── Nothing selected ────────────────────────────────────────────────

  List<Widget> _project(L t) {
    final luma = context.luma;
    final project = _c.project;
    return [
      Text(
        t.videoMakerYourVideo,
        style: TextStyle(
          color: luma.textPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
      VmLabel(t.videoMakerShape),
      VmChoice<VideoAspect>(
        options: VideoAspect.values,
        selected: project.aspect,
        icon: aspectIcon,
        label: (v) => '${aspectName(t, v)} ${v.label}',
        onSelect: (v) {
          if (v != project.aspect) _c.apply(project.copyWith(aspect: v));
        },
      ),
      const SizedBox(height: 18),
      Text(
        t.videoMakerSelectHint,
        style: TextStyle(color: luma.textMuted, fontSize: 12.5, height: 1.45),
      ),
    ];
  }

  // ── Clips ───────────────────────────────────────────────────────────

  List<Widget> _module(L t, ModuleClip clip) {
    final module = moduleById(clip.moduleId);
    if (module == null) return const [];
    final luma = context.luma;
    final children = <Widget>[const SizedBox(height: 6)];
    String? group;
    var compact = <ModuleField>[];

    void flushCompact() {
      if (compact.isEmpty) return;
      final fields = compact;
      compact = [];
      children.add(const SizedBox(height: 10));
      children.add(LayoutBuilder(
        builder: (context, box) {
          const gap = 8.0;
          final width = (box.maxWidth - gap * 2) / 3;
          return Wrap(
            spacing: gap,
            runSpacing: 10,
            children: [
              for (final f in fields)
                SizedBox(width: width, child: _field(t, clip, f, dense: true)),
            ],
          );
        },
      ));
    }

    for (final f in module.fields) {
      if (f.group == 'months') {
        compact.add(f);
        continue;
      }
      flushCompact();
      if (f.group != group && (f.group?.startsWith('#') ?? false)) {
        children.add(VmLabel(f.group!, top: 16));
      } else {
        children.add(const SizedBox(height: 10));
      }
      group = f.group;
      children.add(_field(t, clip, f));
    }
    flushCompact();

    children
      ..add(VmLabel(t.videoMakerColors, top: 22))
      ..add(Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var i = 0; i < kScenePalettes.length; i++)
            _PaletteSwatch(
              palette: kScenePalettes[i],
              label: '${t.videoMakerColors} ${i + 1}',
              selected: paletteById(clip.paletteId).id == kScenePalettes[i].id,
              ring: luma.accent,
              onTap: () =>
                  _c.updateClip(clip.copyWith(paletteId: kScenePalettes[i].id)),
            ),
        ],
      ));
    return children;
  }

  Widget _field(L t, ModuleClip clip, ModuleField f, {bool dense = false}) {
    final value = clip.values[f.id] ?? '';
    if (f.type == ModuleFieldType.picture) {
      return _PictureField(
        label: f.label(t),
        path: value,
        cache: widget.cache,
        onPick: () => _pickModulePicture(clip.id, f.id),
        onClear: value.isEmpty
            ? null
            : () => _c.setModuleValue(clip.id, f.id, ''),
      );
    }
    return VmTextField(
      key: ValueKey('${clip.id}-${f.id}'),
      label: f.label(t),
      value: value,
      dense: dense,
      lines: f.type == ModuleFieldType.paragraph ? 5 : 1,
      focusNode: _node(f.id),
      onChanged: (v) => _c.setModuleValue(clip.id, f.id, v),
    );
  }

  List<Widget> _image(L t, ImageClip clip) => [
        VmLabel(t.videoMakerFit),
        VmChoice<bool>(
          options: const [true, false],
          selected: clip.fill,
          label: (v) => v ? t.videoMakerFitFill : t.videoMakerFitWhole,
          onSelect: (v) => _c.updateClip(clip.copyWith(fill: v)),
        ),
        VmLabel(t.videoMakerMotion),
        VmChoice<ImageMotion>(
          options: ImageMotion.values,
          selected: clip.motion,
          label: (v) => _motionName(t, v),
          onSelect: (v) => _c.updateClip(clip.copyWith(motion: v)),
        ),
        const SizedBox(height: 14),
        VmButton(
          label: t.videoMakerReplacePicture,
          icon: Icons.image_outlined,
          onTap: () async {
            final path = await _pickPicture();
            if (path != null) _c.updateClip(clip.copyWith(path: path));
          },
        ),
      ];

  List<Widget> _video(L t, VideoClip clip) => [
        VmLabel(t.videoMakerFit),
        VmChoice<bool>(
          options: const [true, false],
          selected: clip.fill,
          label: (v) => v ? t.videoMakerFitFill : t.videoMakerFitWhole,
          onSelect: (v) => _c.updateClip(clip.copyWith(fill: v)),
        ),
        if (clip.hasAudio)
          VmSlider(
            label: t.videoMakerVolume,
            value: clip.volume,
            min: 0,
            max: 2,
            display: _percent,
            onChanged: (v) => _c.updateClip(
              clip.copyWith(volume: v),
              mergeKey: 'volume-${clip.id}',
            ),
          ),
      ];

  List<Widget> _clipShared(L t, TrackClip clip) {
    final first = _c.project.clips.first.id == clip.id;
    final longest = clip is VideoClip
        ? clip.sourceDuration - clip.trimStart
        : math.max(15.0, clip.duration);
    return [
      VmSlider(
        label: t.videoMakerLength,
        value: clip.duration,
        min: math.min(1, longest),
        max: longest,
        display: _seconds,
        onChanged: (v) => _c.setClipDuration(
          clip.id,
          (v * 10).round() / 10,
          mergeKey: 'length-${clip.id}',
        ),
      ),
      if (!first) ...[
        VmLabel(t.videoMakerTransition, top: 8),
        VmChoice<ClipTransition>(
          options: ClipTransition.values,
          selected: clip.transition,
          label: (v) => transitionName(t, v),
          onSelect: (v) => _c.updateClip(clip.rebase(transition: v)),
        ),
        const SizedBox(height: 10),
        VmButton(
          label: t.videoMakerTransitionAll,
          icon: Icons.done_all_rounded,
          onTap: () => _c.setTransitionEverywhere(clip.transition),
        ),
      ],
    ];
  }

  // ── Overlays ────────────────────────────────────────────────────────

  List<Widget> _textOverlay(L t, OverlayItem o) {
    void change(OverlayItem next, [String? key]) =>
        _c.updateOverlay(next, mergeKey: key == null ? null : '$key-${o.id}');
    return [
      ..._header(t.videoMakerTabText),
      const SizedBox(height: 12),
      VmTextField(
        key: ValueKey('text-${o.id}'),
        label: t.videoMakerTabText,
        value: o.text,
        lines: 4,
        onChanged: (v) => change(o.copyWith(text: v), 'text'),
      ),
      VmLabel(t.videoMakerFont),
      VmChoice<SceneFont>(
        options: SceneFont.all,
        selected: SceneFont.byId(o.font),
        label: (f) => _fontName(t, f.id),
        onSelect: (f) => change(o.copyWith(font: f.id)),
      ),
      VmLabel(t.videoMakerLook),
      VmChoice<TextLook>(
        options: TextLook.values,
        selected: o.look,
        label: (v) => _lookName(t, v),
        onSelect: (v) => change(o.copyWith(look: v)),
      ),
      VmLabel(t.commonColor),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final c in _textColors)
            _ColorDot(
              color: Color(c),
              selected: c == o.color,
              ring: context.luma.accent,
              border: context.luma.border,
              onTap: () => change(o.copyWith(color: c)),
            ),
        ],
      ),
      ..._overlayShared(t, o, change, maxSize: 0.35),
    ];
  }

  List<Widget> _pictureOverlay(L t, OverlayItem o) {
    void change(OverlayItem next, [String? key]) =>
        _c.updateOverlay(next, mergeKey: key == null ? null : '$key-${o.id}');
    return [
      ..._header(t.videoMakerFieldPicture),
      ..._overlayShared(t, o, change, maxSize: 1.6),
    ];
  }

  List<Widget> _overlayShared(
    L t,
    OverlayItem o,
    void Function(OverlayItem next, [String? key]) change, {
    required double maxSize,
  }) =>
      [
        VmSlider(
          label: t.commonSize,
          value: o.size,
          min: 0.02,
          max: maxSize,
          display: _percent,
          onChanged: (v) => change(o.copyWith(size: v), 'size'),
        ),
        VmSlider(
          label: t.videoMakerRotation,
          value: o.rotation,
          min: -180,
          max: 180,
          display: (v) => '${v.round()}°',
          onChanged: (v) => change(
            o.copyWith(rotation: v.abs() < 3 ? 0 : v.roundToDouble()),
            'turn',
          ),
        ),
        VmSlider(
          label: t.videoMakerLength,
          value: o.duration,
          min: 0.5,
          max: math.max(15, o.duration),
          display: _seconds,
          onChanged: (v) =>
              change(o.copyWith(duration: (v * 10).round() / 10), 'length'),
        ),
        VmLabel(t.videoMakerAnimation, top: 8),
        VmChoice<OverlayAnimation>(
          options: [
            for (final a in OverlayAnimation.values)
              if (o.isText || a != OverlayAnimation.typewriter) a,
          ],
          selected: o.animation,
          label: (v) => _animationName(t, v),
          onSelect: (v) => change(o.copyWith(animation: v)),
        ),
      ];

  // ── Sound ───────────────────────────────────────────────────────────

  List<Widget> _audio(L t, AudioItem a) => [
        ..._header(a.name),
        VmSlider(
          label: t.videoMakerVolume,
          value: a.volume,
          min: 0,
          max: 2,
          display: _percent,
          onChanged: (v) => _c.updateAudio(a.copyWith(volume: v),
              mergeKey: 'volume-${a.id}'),
        ),
        VmSlider(
          label: t.videoMakerFadeIn,
          value: a.fadeIn,
          min: 0,
          max: 5,
          display: _seconds,
          onChanged: (v) => _c.updateAudio(a.copyWith(fadeIn: v),
              mergeKey: 'fadein-${a.id}'),
        ),
        VmSlider(
          label: t.videoMakerFadeOut,
          value: a.fadeOut,
          min: 0,
          max: 5,
          display: _seconds,
          onChanged: (v) => _c.updateAudio(a.copyWith(fadeOut: v),
              mergeKey: 'fadeout-${a.id}'),
        ),
        if (a.sourceDuration - a.duration > 0.2)
          VmSlider(
            label: t.videoMakerStartsAt,
            value: a.trimStart,
            min: 0,
            max: a.sourceDuration - a.duration,
            display: clockLabel,
            onChanged: (v) => _c.updateAudio(a.copyWith(trimStart: v),
                mergeKey: 'trim-${a.id}'),
          ),
      ];
}

class _PictureField extends StatelessWidget {
  const _PictureField({
    required this.label,
    required this.path,
    required this.cache,
    required this.onPick,
    required this.onClear,
  });

  final String label;
  final String path;
  final MediaCache cache;
  final VoidCallback onPick;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final image = path.isEmpty ? null : cache.picture(path);
    final gone = cache.missing.contains(path);
    return Material(
      color: luma.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: gone ? luma.danger : luma.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        hoverColor: luma.surfaceHover,
        onTap: onPick,
        child: Padding(
          padding: const EdgeInsets.all(7),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(7),
                child: SizedBox.square(
                  dimension: 42,
                  child: image != null
                      ? RawImage(image: image, fit: BoxFit.cover)
                      : ColoredBox(
                          color: luma.accentSubtle,
                          child: Icon(
                            gone
                                ? Icons.broken_image_outlined
                                : Icons.add_photo_alternate_outlined,
                            color: gone ? luma.danger : luma.accent,
                            size: 20,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      gone
                          ? t.videoMakerFileMissing
                          : path.isEmpty
                              ? t.videoMakerChoosePicture
                              : path.split(RegExp(r'[\\/]')).last,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: gone ? luma.danger : luma.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (onClear != null)
                VmIconButton(
                  icon: Icons.close_rounded,
                  tooltip: t.commonRemove,
                  size: 32,
                  onTap: onClear,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PaletteSwatch extends StatelessWidget {
  const _PaletteSwatch({
    required this.palette,
    required this.label,
    required this.selected,
    required this.ring,
    required this.onTap,
  });

  final ScenePalette palette;
  final String label;
  final bool selected;
  final Color ring;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(11),
          child: Container(
            width: 58,
            height: 38,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: selected ? ring : Colors.transparent,
                width: 2,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < palette.swatch.length; i++)
                    Expanded(
                      flex: i == 0 ? 2 : 1,
                      child: ColoredBox(color: palette.swatch[i]),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.color,
    required this.selected,
    required this.ring,
    required this.border,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final Color ring;
  final Color border;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            width: 34,
            height: 34,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? ring : Colors.transparent,
                width: 2,
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: border),
              ),
            ),
          ),
        ),
      );
}
