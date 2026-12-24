import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../../theme/luma_theme.dart';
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

/// The picture in [file], blurred until only its colours and light are left.
///
/// The blur is done once, on a small copy, so a page that scrolls over it
/// costs no more than one over any other picture.
@immutable
class BlurredFileImage extends ImageProvider<BlurredFileImage> {
  const BlurredFileImage(this.file);

  final File file;

  static const _width = 160;
  static const _sigma = 7.0;

  @override
  Future<BlurredFileImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    BlurredFileImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(_load());

  Future<ImageInfo> _load() async {
    final codec = await ui.instantiateImageCodec(
      await file.readAsBytes(),
      targetWidth: _width,
    );
    try {
      final small = (await codec.getNextFrame()).image;
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawImage(
        small,
        Offset.zero,
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: _sigma,
            sigmaY: _sigma,
            tileMode: TileMode.clamp,
          ),
      );
      final picture = recorder.endRecording();
      try {
        return ImageInfo(
          image: await picture.toImage(small.width, small.height),
        );
      } finally {
        picture.dispose();
        small.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  @override
  bool operator ==(Object other) =>
      other is BlurredFileImage && other.file.path == file.path;

  @override
  int get hashCode => Object.hash(BlurredFileImage, file.path);
}

/// The featured instance's art across the whole launcher, shaded where the
/// top bar, the title and the cards sit on it. A new picture is decoded
/// before it fades in, so switching never flashes black.
///
/// With [blurred] it is what lies behind every other page: out of focus, and
/// washed with the theme's background so ordinary text reads on it.
class KeyArtBackdrop extends StatefulWidget {
  const KeyArtBackdrop({
    super.key,
    required this.file,
    required this.seed,
    this.blurred = false,
    this.onShown,
    this.covered,
  });

  final File? file;
  final String seed;
  final bool blurred;

  /// Called when a picture has been decoded and starts to fade in.
  final VoidCallback? onShown;

  /// Whether something lies over all of this. A picture that arrives then is
  /// there at once: nobody would see it fade in.
  final bool Function()? covered;

  @override
  State<KeyArtBackdrop> createState() => _KeyArtBackdropState();
}

class _KeyArtBackdropState extends State<KeyArtBackdrop> {
  File? _shown;
  String? _pending;

  /// Counts the pictures that arrived under a cover. Each gets a switcher of
  /// its own, because the first thing in one does not fade.
  int _coveredChanges = 0;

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

  ImageProvider _picture(File file) =>
      widget.blurred ? BlurredFileImage(file) : FileImage(file);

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
      _picture(next),
      context,
      onError: (_, _) => failed = true,
    ).then((_) {
      if (!mounted || _pending != next.path) return;
      _pending = null;
      if (failed) return;
      setState(() {
        _shown = next;
        if (widget.covered?.call() ?? false) _coveredChanges++;
      });
      widget.onShown?.call();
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
    final luma = context.luma;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final still = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: widget.blurred ? luma.background : Colors.black),
          AnimatedSwitcher(
            key: ValueKey(_coveredChanges),
            duration: still ? Duration.zero : const Duration(milliseconds: 420),
            layoutBuilder: (current, previous) =>
                Stack(fit: StackFit.expand, children: [...previous, ?current]),
            child: shown == null
                ? KeyArtPlaceholder(
                    key: ValueKey('placeholder ${widget.seed}'),
                    seed: widget.seed,
                  )
                : Image(
                    image: _picture(shown),
                    key: ValueKey(shown.path),
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, _, _) =>
                        KeyArtPlaceholder(seed: widget.seed),
                  ),
          ),
          if (widget.blurred)
            ColoredBox(
              color: luma.background.withValues(alpha: isDark ? 0.82 : 0.8),
            )
          else ...[
            _shade(Alignment.centerLeft, Alignment.centerRight, 0.78, 0.58),
            _shade(Alignment.topCenter, Alignment.bottomCenter, 0.82, 0.26),
            _shade(Alignment.bottomCenter, Alignment.topCenter, 0.82, 0.5),
          ],
        ],
      ),
    );
  }
}
