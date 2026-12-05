import '../image_convert.dart';
import '../media/media_formats.dart';

/// What a batch file is converted as, decided by its extension.
enum BatchKind { image, audio, video }

/// Picks the converter for [name] from its extension, or null when no
/// converter takes it (those files are never added to a batch).
BatchKind? batchKindOf(String name) {
  final ext = batchExtensionOf(name);
  if (ext.isEmpty) return null;
  if (ImageConvert.inputExtensions.contains(ext)) return BatchKind.image;
  if (kAudioInputExtensions.contains(ext)) return BatchKind.audio;
  if (kVideoInputExtensions.contains(ext)) return BatchKind.video;
  return null;
}

/// The lowercase extension of [name] without the dot, or '' when it has none.
String batchExtensionOf(String name) {
  final base = batchBaseName(name);
  final dot = base.lastIndexOf('.');
  return dot <= 0 ? '' : base.substring(dot + 1).toLowerCase();
}

/// [name] without its extension.
String batchStemOf(String name) {
  final base = batchBaseName(name);
  final dot = base.lastIndexOf('.');
  return dot <= 0 ? base : base.substring(0, dot);
}

/// The last segment of [path], whichever separator it uses.
String batchBaseName(String path) {
  final cut = path.lastIndexOf(RegExp(r'[\\/]'));
  return cut < 0 ? path : path.substring(cut + 1);
}

/// The folder holding [path], whichever separator it uses.
String batchParentDir(String path) {
  final cut = path.lastIndexOf(RegExp(r'[\\/]'));
  if (cut < 0) return '';
  if (cut == 0) return path.substring(0, 1);
  return path.substring(0, cut);
}

/// True when converting from [sourceExtension] to [targetExtension] would
/// produce the same kind of file (`jpeg` and `jpg` count as one).
bool batchSameFormat(String sourceExtension, String targetExtension) =>
    _canonical(sourceExtension) == _canonical(targetExtension);

String _canonical(String ext) {
  final e = ext.toLowerCase();
  if (e == 'jpeg' || e == 'oip') return 'jpg';
  if (e == 'tif') return 'tiff';
  return e;
}

/// One file queued for a batch.
class BatchSource {
  const BatchSource({
    required this.path,
    required this.size,
    this.relativeDir = '',
  });

  /// Absolute path of the original.
  final String path;

  final int size;

  /// Where the file sat below the folder it was added with, starting with
  /// that folder's own name and using `/` (e.g. `Holiday/day 2`). Empty for
  /// files picked one by one.
  final String relativeDir;

  String get name => batchBaseName(path);
  String get stem => batchStemOf(path);
  String get extension => batchExtensionOf(path);
  BatchKind? get kind => batchKindOf(path);
}

/// Where converted files go.
enum BatchOutputMode {
  /// Into one folder the user picks.
  folder,

  /// Into the folder each original sits in, next to it.
  besideOriginals,
}

/// Everything a batch run needs to know besides the files.
class BatchSettings {
  const BatchSettings({
    this.imageTarget = PictureFormat.png,
    this.jpgQuality = 90,
    this.audioTarget = 0,
    this.audioQuality = 1,
    this.videoTarget = 0,
    this.videoQuality = 1,
    this.outputMode = BatchOutputMode.folder,
    this.outputFolder,
    this.keepStructure = true,
    this.nameTemplate = BatchNaming.defaultTemplate,
    this.skipSameFormat = true,
  });

  final PictureFormat imageTarget;
  final int jpgQuality;

  /// Index into [kAudioTargets].
  final int audioTarget;
  final int audioQuality;

  /// Index into [kVideoTargets].
  final int videoTarget;
  final int videoQuality;

  final BatchOutputMode outputMode;
  final String? outputFolder;

  /// With [BatchOutputMode.folder], recreate the added folders' layout under
  /// [outputFolder] instead of putting every file side by side.
  final bool keepStructure;

  final String nameTemplate;

  /// Leave a file alone when it is already in its target format.
  final bool skipSameFormat;

  MediaFormat get audioFormat => kAudioTargets[audioTarget];
  MediaFormat get videoFormat => kVideoTargets[videoTarget];

  /// The extension a file of [kind] is written with.
  String targetExtension(BatchKind kind) => switch (kind) {
        BatchKind.image => imageTarget.extension,
        BatchKind.audio => audioFormat.extension,
        BatchKind.video => videoFormat.extension,
      };

  /// Whether the run can start: a folder is picked when one is needed.
  bool get hasDestination =>
      outputMode == BatchOutputMode.besideOriginals ||
      (outputFolder != null && outputFolder!.isNotEmpty);

  BatchSettings copyWith({
    PictureFormat? imageTarget,
    int? jpgQuality,
    int? audioTarget,
    int? audioQuality,
    int? videoTarget,
    int? videoQuality,
    BatchOutputMode? outputMode,
    String? outputFolder,
    bool? keepStructure,
    String? nameTemplate,
    bool? skipSameFormat,
  }) =>
      BatchSettings(
        imageTarget: imageTarget ?? this.imageTarget,
        jpgQuality: jpgQuality ?? this.jpgQuality,
        audioTarget: audioTarget ?? this.audioTarget,
        audioQuality: audioQuality ?? this.audioQuality,
        videoTarget: videoTarget ?? this.videoTarget,
        videoQuality: videoQuality ?? this.videoQuality,
        outputMode: outputMode ?? this.outputMode,
        outputFolder: outputFolder ?? this.outputFolder,
        keepStructure: keepStructure ?? this.keepStructure,
        nameTemplate: nameTemplate ?? this.nameTemplate,
        skipSameFormat: skipSameFormat ?? this.skipSameFormat,
      );
}

/// Output file names built from a template.
///
/// Tokens: `{name}` the original name without extension, `{n}` the file's
/// number in the batch (zero-padded to the batch size), `{ext}` the original
/// extension, `{date}` the run's date as `yyyy-MM-dd`. The new extension is
/// always added after the template.
class BatchNaming {
  const BatchNaming._();

  static const defaultTemplate = '{name}';

  static String render(
    String template, {
    required String stem,
    required int index,
    required int total,
    required String sourceExtension,
    required DateTime date,
  }) {
    final width = '$total'.length;
    final d = '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
    final rendered = template
        .replaceAll('{name}', stem)
        .replaceAll('{n}', '$index'.padLeft(width, '0'))
        .replaceAll('{ext}', sourceExtension)
        .replaceAll('{date}', d);
    final clean = sanitize(rendered);
    return clean.isEmpty ? sanitize(stem) : clean;
  }

  /// Makes [name] safe as one file name on every desktop OS: path separators
  /// and characters Windows refuses become `_`, and trailing dots and spaces
  /// (which Windows silently drops) are trimmed.
  static String sanitize(String name) {
    var out = name.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_').trim();
    while (out.endsWith('.') || out.endsWith(' ')) {
      out = out.substring(0, out.length - 1);
    }
    return out;
  }
}

/// The folder a converted [source] is written to.
String batchOutputDir({
  required BatchSource source,
  required BatchSettings settings,
  required String separator,
}) {
  if (settings.outputMode == BatchOutputMode.besideOriginals) {
    return batchParentDir(source.path);
  }
  final root = settings.outputFolder!;
  if (!settings.keepStructure || source.relativeDir.isEmpty) return root;
  final parts = source.relativeDir
      .split('/')
      .map(BatchNaming.sanitize)
      .where((p) => p.isNotEmpty && p != '..');
  return [root, ...parts].join(separator);
}

/// A path in [dir] for `name.ext` that is neither on disk nor already
/// handed out in this run, adding ` (2)`, ` (3)`… before the extension.
/// The returned path is added to [claimed].
Future<String> claimUniquePath({
  required String dir,
  required String name,
  required String extension,
  required String separator,
  required Future<bool> Function(String path) exists,
  required Set<String> claimed,
}) async {
  final prefix = dir.isEmpty || dir.endsWith(separator) ? dir : '$dir$separator';
  for (var i = 1;; i++) {
    final candidate =
        i == 1 ? '$prefix$name.$extension' : '$prefix$name ($i).$extension';
    final key = candidate.toLowerCase();
    if (claimed.contains(key)) continue;
    if (await exists(candidate)) continue;
    claimed.add(key);
    return candidate;
  }
}
