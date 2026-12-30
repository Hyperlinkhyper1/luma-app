/// Reads an audio file from disk into memory, for the soundboard.
library;

export 'sound_decoder_stub.dart' if (dart.library.io) 'sound_decoder_io.dart';
