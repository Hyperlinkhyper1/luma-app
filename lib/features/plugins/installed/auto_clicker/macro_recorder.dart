/// Cross-platform facade over the macro recorder.
///
/// On Windows this drives the real Win32 low-level hooks; elsewhere it
/// resolves to a stub that reports "unsupported".
library;

export 'macro_recorder_stub.dart'
    if (dart.library.io) 'macro_recorder_io.dart';
