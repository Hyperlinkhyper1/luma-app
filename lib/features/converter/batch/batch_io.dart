/// Disk access for the batch converter: the real [BatchIo], folder scanning
/// and revealing the output folder on desktop, and a stub that reports batch
/// mode as unavailable everywhere else.
library;

export 'batch_io_stub.dart' if (dart.library.io) 'batch_io_io.dart';
