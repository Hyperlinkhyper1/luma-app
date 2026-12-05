import 'package:flutter/foundation.dart';

import '../image_convert.dart';
import '../media/ffmpeg_service.dart';
import 'batch_plan.dart';

/// The file operations a batch run needs, so tests can run one without
/// touching the disk or ffmpeg.
abstract class BatchIo {
  String get separator;

  Future<bool> exists(String path);

  Future<void> createDir(String path);

  Future<Uint8List> read(String path);

  /// Writes [bytes] to [path] without leaving a half-written file behind if
  /// it fails.
  Future<void> write(String path, Uint8List bytes);

  /// Runs ffmpeg on [input] with [args] and writes the result to [output],
  /// returning its size in bytes.
  Future<int> transcode({
    required String input,
    required List<String> args,
    required String output,
  });
}

/// Turns decoded image bytes of [source] format into [target] bytes.
typedef BatchImageEncoder = Future<Uint8List> Function(
  Uint8List bytes,
  PictureFormat source,
  PictureFormat target,
  int jpgQuality,
);

enum BatchItemStatus { queued, working, done, skipped, failed }

enum BatchSkipReason {
  /// Already in the target format and the user asked to leave those alone.
  sameFormat,

  /// The bytes are not a picture luma can read, whatever the extension says.
  unreadable,
}

/// One file of the batch and how it went.
class BatchItem {
  BatchItem(this.source);

  final BatchSource source;
  BatchItemStatus status = BatchItemStatus.queued;
  String? outputPath;
  int? outputSize;
  String? error;
  BatchSkipReason? skipReason;

  bool get finished =>
      status == BatchItemStatus.done || status == BatchItemStatus.skipped;

  void _reset() {
    status = BatchItemStatus.queued;
    outputPath = null;
    outputSize = null;
    error = null;
    skipReason = null;
  }
}

/// Holds the batch queue and converts it one file at a time.
///
/// Files are converted in order. Cancelling lets the file in progress finish
/// (an ffmpeg run cannot be stopped halfway cleanly) and leaves the rest
/// queued, so the next run picks them up. Nothing is ever overwritten: a name
/// already on disk, or already given to an earlier file in the run, gets
/// ` (2)`, ` (3)`… added.
class BatchRunner extends ChangeNotifier {
  BatchRunner({
    required this.io,
    required this.encodeImage,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final BatchIo io;
  final BatchImageEncoder encodeImage;
  final DateTime Function() _clock;

  final List<BatchItem> _items = [];
  List<BatchItem> get items => List.unmodifiable(_items);

  bool _running = false;
  bool get running => _running;

  bool _cancelRequested = false;
  bool get cancelRequested => _cancelRequested;

  bool _disposed = false;

  int _runTotal = 0;
  int _runFinished = 0;

  /// Files handled so far in the current (or last) run, out of how many it
  /// set out to do.
  ({int finished, int total}) get runProgress =>
      (finished: _runFinished, total: _runTotal);

  /// Queues [sources], ignoring files already in the queue. Returns how many
  /// were new.
  int add(Iterable<BatchSource> sources) {
    if (_running) return 0;
    final known = {for (final i in _items) i.source.path.toLowerCase()};
    var added = 0;
    for (final s in sources) {
      if (s.kind == null) continue;
      if (known.add(s.path.toLowerCase())) {
        _items.add(BatchItem(s));
        added++;
      }
    }
    if (added > 0) _notify();
    return added;
  }

  void remove(BatchItem item) {
    if (_running) return;
    if (_items.remove(item)) _notify();
  }

  void clear() {
    if (_running) return;
    _items.clear();
    _notify();
  }

  /// Drops the files that are done or skipped, keeping queued and failed.
  void clearFinished() {
    if (_running) return;
    _items.removeWhere((i) => i.finished);
    _notify();
  }

  int count(BatchItemStatus status) =>
      _items.where((i) => i.status == status).length;

  /// Kinds present among the queued files, in [BatchKind] order.
  Set<BatchKind> get kinds => {
        for (final k in BatchKind.values)
          if (_items.any((i) => i.source.kind == k)) k,
      };

  /// Files that the next [run] will convert.
  int get pending => _items
      .where((i) =>
          i.status == BatchItemStatus.queued ||
          i.status == BatchItemStatus.failed)
      .length;

  /// Bytes in, bytes out, over the files converted so far.
  ({int input, int output}) get totals {
    var input = 0, output = 0;
    for (final i in _items) {
      if (i.status != BatchItemStatus.done) continue;
      input += i.source.size;
      output += i.outputSize ?? 0;
    }
    return (input: input, output: output);
  }

  void cancel() {
    if (!_running || _cancelRequested) return;
    _cancelRequested = true;
    _notify();
  }

  /// Converts every queued or failed file with [settings].
  Future<void> run(BatchSettings settings) async {
    if (_running || !settings.hasDestination) return;
    _running = true;
    _cancelRequested = false;
    final todo = [
      for (final i in _items)
        if (!i.finished) i.._reset(),
    ];
    _runTotal = todo.length;
    _runFinished = 0;
    _notify();

    final date = _clock();
    final claimed = <String>{};
    final total = _items.length;
    try {
      for (final item in todo) {
        if (_cancelRequested || _disposed) break;
        item.status = BatchItemStatus.working;
        _notify();
        await _convert(
          item,
          settings,
          index: _items.indexOf(item) + 1,
          total: total,
          date: date,
          claimed: claimed,
        );
        _runFinished++;
        _notify();
      }
    } finally {
      for (final item in todo) {
        if (item.status == BatchItemStatus.working) {
          item.status = BatchItemStatus.queued;
        }
      }
      _running = false;
      _cancelRequested = false;
      _notify();
    }
  }

  Future<void> _convert(
    BatchItem item,
    BatchSettings settings, {
    required int index,
    required int total,
    required DateTime date,
    required Set<String> claimed,
  }) async {
    final source = item.source;
    final kind = source.kind!;
    final targetExt = settings.targetExtension(kind);
    try {
      Uint8List? imageBytes;
      PictureFormat? imageSource;
      if (kind == BatchKind.image) {
        imageBytes = await io.read(source.path);
        imageSource = ImageConvert.detect(imageBytes, source.name);
        if (imageSource == null) {
          item
            ..status = BatchItemStatus.skipped
            ..skipReason = BatchSkipReason.unreadable;
          return;
        }
        if (settings.skipSameFormat && imageSource == settings.imageTarget) {
          item
            ..status = BatchItemStatus.skipped
            ..skipReason = BatchSkipReason.sameFormat;
          return;
        }
      } else if (settings.skipSameFormat &&
          batchSameFormat(source.extension, targetExt)) {
        item
          ..status = BatchItemStatus.skipped
          ..skipReason = BatchSkipReason.sameFormat;
        return;
      }

      final dir = batchOutputDir(
        source: source,
        settings: settings,
        separator: io.separator,
      );
      await io.createDir(dir);
      final name = BatchNaming.render(
        settings.nameTemplate,
        stem: source.stem,
        index: index,
        total: total,
        sourceExtension: source.extension,
        date: date,
      );
      final out = await claimUniquePath(
        dir: dir,
        name: name,
        extension: targetExt,
        separator: io.separator,
        exists: io.exists,
        claimed: claimed,
      );

      final int size;
      if (kind == BatchKind.image) {
        final bytes = await encodeImage(
          imageBytes!,
          imageSource!,
          settings.imageTarget,
          settings.jpgQuality,
        );
        await io.write(out, bytes);
        size = bytes.length;
      } else {
        final format = kind == BatchKind.audio
            ? settings.audioFormat
            : settings.videoFormat;
        final quality = kind == BatchKind.audio
            ? settings.audioQuality
            : settings.videoQuality;
        size = await io.transcode(
          input: source.path,
          args: format.argsFor(quality),
          output: out,
        );
      }
      item
        ..status = BatchItemStatus.done
        ..outputPath = out
        ..outputSize = size;
    } on FfmpegException catch (e) {
      _fail(item, e.message);
    } on FormatException catch (e) {
      _fail(item, e.message);
    } catch (e) {
      _fail(item, '$e');
    }
  }

  void _fail(BatchItem item, String message) {
    item
      ..status = BatchItemStatus.failed
      ..error = message;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelRequested = true;
    super.dispose();
  }
}
