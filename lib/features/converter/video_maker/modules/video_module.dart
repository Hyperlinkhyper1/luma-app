import 'package:flutter/widgets.dart';

import '../../../../l10n/app_localizations.dart';
import '../model/video_project.dart';
import '../render/scene_kit.dart';
import 'wrapped_preset.dart';

enum ModuleFieldType { text, paragraph, number, picture }

/// Something about a module the user fills in.
class ModuleField {
  const ModuleField(
    this.id,
    this.type,
    this.label, {
    this.initial,
    this.group,
  });

  final String id;
  final ModuleFieldType type;
  final String Function(L t) label;

  /// What a freshly added module says here.
  final String Function(L t)? initial;

  /// Fields that belong together, like the parts of one row of a list, share
  /// a heading.
  final String? group;
}

/// An animated scene with fields to fill in. The building block of a preset.
class VideoModule {
  const VideoModule({
    required this.id,
    required this.name,
    required this.palette,
    required this.seconds,
    required this.fields,
    required this.paint,
    this.poster = 2.4,
  });

  final String id;
  final String Function(L t) name;

  /// The colors it starts out in.
  final String palette;
  final double seconds;
  final List<ModuleField> fields;
  final void Function(Scene s) paint;

  /// The moment that shows it best standing still.
  final double poster;

  ModuleField? field(String id) {
    for (final f in fields) {
      if (f.id == id) return f;
    }
    return null;
  }

  bool isPicture(String fieldId) =>
      field(fieldId)?.type == ModuleFieldType.picture;

  /// The module as it arrives on the timeline.
  ModuleClip toClip(L t, {ClipTransition transition = ClipTransition.none}) =>
      ModuleClip(
        id: newVideoId('clip'),
        duration: seconds,
        transition: transition,
        moduleId: id,
        paletteId: palette,
        values: initialValues(t),
      );

  Map<String, String> initialValues(L t) => {
        for (final f in fields) f.id: f.initial?.call(t) ?? '',
      };
}

/// A themed set of modules, plus the video a user starts out with.
class VideoPreset {
  const VideoPreset({
    required this.id,
    required this.icon,
    required this.name,
    required this.description,
    required this.modules,
    required this.starter,
    required this.transitions,
  });

  final String id;
  final IconData icon;
  final String Function(L t) name;
  final String Function(L t) description;
  final List<VideoModule> modules;

  /// Module ids, in the order they appear in a fresh video.
  final List<String> starter;

  /// Transitions between those, used in turn.
  final List<ClipTransition> transitions;

  List<TrackClip> starterClips(L t) => [
        for (var i = 0; i < starter.length; i++)
          if (moduleById(starter[i]) case final VideoModule m)
            m.toClip(
              t,
              transition: i == 0
                  ? ClipTransition.none
                  : transitions[(i - 1) % transitions.length],
            ),
      ];
}

/// Every preset, in the order shown.
final List<VideoPreset> kVideoPresets = [wrappedPreset];

final Map<String, VideoModule> _modules = {
  for (final p in kVideoPresets)
    for (final m in p.modules) m.id: m,
};

VideoModule? moduleById(String id) => _modules[id];

/// Every picture file a project draws from.
Set<String> projectPictures(VideoProject project) => {
      for (final c in project.clips)
        if (c is ImageClip)
          c.path
        else if (c is ModuleClip)
          for (final e in c.values.entries)
            if (e.value.isNotEmpty &&
                (moduleById(c.moduleId)?.isPicture(e.key) ?? false))
              e.value,
      for (final o in project.overlays)
        if (o.path != null) o.path!,
    };
