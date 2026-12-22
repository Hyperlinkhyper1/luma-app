import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../data/minecraft_launcher_database.dart';
import '../logic/key_art.dart';
import '../logic/launcher_prefs.dart';
import '../logic/library_view.dart';
import 'launcher_kit.dart';

/// Text on the art. The scene is always dark, whatever luma's theme is.
const kOnArt = Colors.white;
const kOnArtMuted = Color(0xD6FFFFFF);

/// The order of Home's cards: pinned, then played last.
List<McInstance> homeInstances(List<McInstance> instances) =>
    sortAndFilterInstances(instances, sort: LibrarySort.lastPlayed);

/// The instance Home puts forward: the one picked, else the first card.
McInstance? featuredInstance(List<McInstance> instances, String? id) =>
    instances.where((i) => i.id == id).firstOrNull ??
    homeInstances(instances).firstOrNull;

/// The art for [instance] if it is on this device, asking for it when not.
/// Null while it downloads, when it can't be had, and when it is turned off.
File? keyArtFile(McInstance? instance) {
  final prefs = LauncherPrefsStore.instance;
  if (!prefs.loaded || !prefs.value.keyArt) return null;
  final art = instance == null ? kKeyArt.first : keyArtFor(instance.versionId);
  unawaited(KeyArtStore.instance.request(art));
  return KeyArtStore.instance.fileFor(art);
}

/// Everything that can change what [keyArtFile] answers.
final keyArtChanges = Listenable.merge([
  KeyArtStore.instance,
  LauncherPrefsStore.instance,
]);

/// What stands in for the art: a dark wash in the instance's own colour,
/// with its block on it when [glyph] is set.
class KeyArtPlaceholder extends StatelessWidget {
  const KeyArtPlaceholder({super.key, required this.seed, this.glyph = false});
  final String seed;
  final bool glyph;

  @override
  Widget build(BuildContext context) {
    final tint = instanceTint(seed);
    Color mix(double alpha) => Color.alphaBlend(
      tint.withValues(alpha: alpha),
      const Color(0xFF101015),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [mix(0.42), mix(0.16), mix(0.04)],
        ),
      ),
      child: SizedBox.expand(
        child: glyph
            ? FractionallySizedBox(
                alignment: const Alignment(0, -0.45),
                heightFactor: 0.46,
                child: FittedBox(child: McBlockGlyph(tint: tint)),
              )
            : null,
      ),
    );
  }
}

/// The featured instance's art across the whole launcher, shaded where the
/// top bar, the title and the cards sit on it. A new picture is decoded
/// before it fades in, so switching never flashes black.
class KeyArtBackdrop extends StatefulWidget {
  const KeyArtBackdrop({super.key, required this.file, required this.seed});

  final File? file;
  final String seed;

  @override
  State<KeyArtBackdrop> createState() => _KeyArtBackdropState();
}

class _KeyArtBackdropState extends State<KeyArtBackdrop> {
  File? _shown;
  String? _pending;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(KeyArtBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    _follow();
  }

  void _follow() {
    final next = widget.file;
    if (next == null) {
      _pending = null;
      _shown = null;
      return;
    }
    if (next.path == _shown?.path) {
      _pending = null;
      return;
    }
    if (next.path == _pending) return;
    _pending = next.path;
    var failed = false;
    precacheImage(
      FileImage(next),
      context,
      onError: (_, _) => failed = true,
    ).then((_) {
      if (!mounted || _pending != next.path) return;
      _pending = null;
      if (!failed) setState(() => _shown = next);
    });
  }

  static Widget _shade(
    AlignmentGeometry begin,
    AlignmentGeometry end,
    double strength,
    double reach,
  ) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: begin,
        end: end,
        stops: [0, reach],
        colors: [Color.fromRGBO(0, 0, 0, strength), const Color(0x00000000)],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    final still = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Colors.black),
          AnimatedSwitcher(
            duration: still ? Duration.zero : const Duration(milliseconds: 420),
            layoutBuilder: (current, previous) =>
                Stack(fit: StackFit.expand, children: [...previous, ?current]),
            child: shown == null
                ? KeyArtPlaceholder(
                    key: ValueKey('placeholder ${widget.seed}'),
                    seed: widget.seed,
                  )
                : Image.file(
                    shown,
                    key: ValueKey(shown.path),
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, _, _) =>
                        KeyArtPlaceholder(seed: widget.seed),
                  ),
          ),
          _shade(Alignment.centerLeft, Alignment.centerRight, 0.78, 0.58),
          _shade(Alignment.topCenter, Alignment.bottomCenter, 0.82, 0.26),
          _shade(Alignment.bottomCenter, Alignment.topCenter, 0.82, 0.5),
        ],
      ),
    );
  }
}
