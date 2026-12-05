/// A selectable output format with its ffmpeg recipe.
///
/// [qualityArgs] holds one args list per quality level. A single entry means
/// the format has no quality choice (lossless / fixed); three entries map to
/// the Smaller / Balanced / High presets.
class MediaFormat {
  const MediaFormat({
    required this.label,
    required this.extension,
    required this.mimeType,
    required this.qualityArgs,
  });

  final String label;
  final String extension;
  final String mimeType;
  final List<List<String>> qualityArgs;

  bool get hasQuality => qualityArgs.length > 1;

  /// The ffmpeg args for quality level [level] (0 Smaller, 1 Balanced,
  /// 2 High); formats without a quality choice ignore it.
  List<String> argsFor(int level) =>
      hasQuality ? qualityArgs[level.clamp(0, 2)] : qualityArgs.first;
}

/// Files the audio converter accepts.
const kAudioInputExtensions = [
  'mp3',
  'ogg',
  'flac',
  'm4a',
  'wav',
  'aac',
  'opus',
  'wma',
  'aiff',
];

/// Output formats of the audio converter.
const kAudioTargets = [
  MediaFormat(
    label: 'MP3',
    extension: 'mp3',
    mimeType: 'audio/mpeg',
    qualityArgs: [
      ['-c:a', 'libmp3lame', '-q:a', '5'],
      ['-c:a', 'libmp3lame', '-q:a', '2'],
      ['-c:a', 'libmp3lame', '-q:a', '0'],
    ],
  ),
  MediaFormat(
    label: 'OGG',
    extension: 'ogg',
    mimeType: 'audio/ogg',
    qualityArgs: [
      ['-c:a', 'libvorbis', '-q:a', '3'],
      ['-c:a', 'libvorbis', '-q:a', '5'],
      ['-c:a', 'libvorbis', '-q:a', '7'],
    ],
  ),
  MediaFormat(
    label: 'M4A',
    extension: 'm4a',
    mimeType: 'audio/mp4',
    qualityArgs: [
      ['-c:a', 'aac', '-b:a', '128k'],
      ['-c:a', 'aac', '-b:a', '192k'],
      ['-c:a', 'aac', '-b:a', '256k'],
    ],
  ),
  MediaFormat(
    label: 'AAC',
    extension: 'aac',
    mimeType: 'audio/aac',
    qualityArgs: [
      ['-c:a', 'aac', '-b:a', '128k'],
      ['-c:a', 'aac', '-b:a', '192k'],
      ['-c:a', 'aac', '-b:a', '256k'],
    ],
  ),
  MediaFormat(
    label: 'FLAC',
    extension: 'flac',
    mimeType: 'audio/flac',
    qualityArgs: [
      ['-c:a', 'flac'],
    ],
  ),
  MediaFormat(
    label: 'WAV',
    extension: 'wav',
    mimeType: 'audio/wav',
    qualityArgs: [
      ['-c:a', 'pcm_s16le'],
    ],
  ),
];

/// Files the video converter accepts.
const kVideoInputExtensions = [
  'mp4',
  'mov',
  'mkv',
  'webm',
  'ogv',
  'mpg',
  'mpeg',
  'm4v',
  'avi',
  'flv',
  'wmv',
];

/// Output formats of the video converter, plus M4A audio extraction.
const kVideoTargets = [
  MediaFormat(
    label: 'MP4',
    extension: 'mp4',
    mimeType: 'video/mp4',
    qualityArgs: [
      [..._h264, '-movflags', '+faststart'],
    ],
  ),
  MediaFormat(
    label: 'MOV',
    extension: 'mov',
    mimeType: 'video/quicktime',
    qualityArgs: [_h264],
  ),
  MediaFormat(
    label: 'M4V',
    extension: 'm4v',
    mimeType: 'video/x-m4v',
    qualityArgs: [_h264],
  ),
  MediaFormat(
    label: 'WEBM',
    extension: 'webm',
    mimeType: 'video/webm',
    qualityArgs: [
      [
        '-c:v',
        'libvpx-vp9',
        '-b:v',
        '0',
        '-crf',
        '32',
        '-row-mt',
        '1',
        '-deadline',
        'good',
        '-c:a',
        'libopus',
        '-b:a',
        '128k',
      ],
    ],
  ),
  MediaFormat(
    label: 'OGV',
    extension: 'ogv',
    mimeType: 'video/ogg',
    qualityArgs: [
      [
        '-c:v',
        'libtheora',
        '-q:v',
        '7',
        '-c:a',
        'libvorbis',
        '-q:a',
        '5',
      ],
    ],
  ),
  MediaFormat(
    label: 'MPG',
    extension: 'mpg',
    mimeType: 'video/mpeg',
    qualityArgs: [_mpeg2],
  ),
  MediaFormat(
    label: 'MPEG',
    extension: 'mpeg',
    mimeType: 'video/mpeg',
    qualityArgs: [_mpeg2],
  ),
  MediaFormat(
    label: 'M4A',
    extension: 'm4a',
    mimeType: 'audio/mp4',
    qualityArgs: [
      ['-vn', '-c:a', 'aac', '-b:a', '192k'],
    ],
  ),
];

const _h264 = [
  '-c:v',
  'libx264',
  '-crf',
  '23',
  '-preset',
  'medium',
  '-pix_fmt',
  'yuv420p',
  '-c:a',
  'aac',
  '-b:a',
  '192k',
];

const _mpeg2 = [
  '-c:v',
  'mpeg2video',
  '-q:v',
  '5',
  '-c:a',
  'mp2',
  '-b:a',
  '192k',
];
