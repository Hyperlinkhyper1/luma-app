import 'dart:io';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';

import 'music_track.dart';

/// What a tag read produced. Everything here is optional: formats and
/// files vary, and the filename guess fills whatever is missing.
class MusicTags {
  const MusicTags({
    this.title,
    this.artist,
    this.album,
    this.trackNumber,
    this.duration,
    this.coverBytes,
  });

  final String? title;
  final String? artist;
  final String? album;
  final int? trackNumber;
  final Duration? duration;
  final Uint8List? coverBytes;

  bool get isEmpty =>
      (title == null || title!.trim().isEmpty) &&
      (artist == null || artist!.trim().isEmpty) &&
      (album == null || album!.trim().isEmpty) &&
      coverBytes == null;
}

/// Reads embedded tags from one audio file. Injectable so tests (and the
/// cache test in particular) can count and fake reads.
typedef MusicTagReader = MusicTags Function(File file);

/// The production reader: `audio_metadata_reader` (MIT, pure Dart — no
/// native library to ship or link). It reads ID3 (MP3/AAC), Vorbis
/// comments (FLAC/Ogg/Opus), MP4 atoms (M4A) and RIFF INFO (WAV), and
/// raises on anything it cannot parse, which the caller treats as "no
/// tags" and falls back to the file name.
MusicTags readMusicTags(File file) {
  try {
    final metadata = readMetadata(file, getImage: true);
    Picture? frontCover;
    for (final picture in metadata.pictures) {
      if (picture.pictureType == PictureType.coverFront) {
        frontCover = picture;
        break;
      }
    }
    frontCover ??= metadata.pictures.isEmpty ? null : metadata.pictures.first;
    return MusicTags(
      title: metadata.title?.trim().isNotEmpty == true
          ? metadata.title!.trim()
          : null,
      artist: metadata.artist?.trim().isNotEmpty == true
          ? metadata.artist!.trim()
          : (metadata.albumArtist?.trim().isNotEmpty == true
              ? metadata.albumArtist!.trim()
              : null),
      album: metadata.album?.trim().isNotEmpty == true
          ? metadata.album!.trim()
          : null,
      trackNumber: metadata.trackNumber,
      duration: metadata.duration,
      coverBytes: cappedCoverBytes(frontCover?.bytes),
    );
  } catch (_) {
    return const MusicTags();
  }
}

/// Builds the library metadata for one file: tags first, then the file
/// name where the tags are missing a usable title (or artist).
MusicTags tagsWithFileNameFallback(MusicTags tags, String path) {
  final guess = guessFromFileName(path);
  final hasTitle = tags.title != null && tags.title!.trim().isNotEmpty;
  return MusicTags(
    title: hasTitle ? tags.title : guess.title,
    artist: tags.artist ?? guess.artist,
    album: tags.album ?? '',
    trackNumber: tags.trackNumber ?? guess.trackNumber,
    duration: tags.duration,
    coverBytes: tags.coverBytes,
  );
}
