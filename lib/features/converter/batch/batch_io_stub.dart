import 'dart:typed_data';

import 'batch_plan.dart';
import 'batch_runner.dart';

/// Batch mode needs real folders to read from and write to.
bool get batchSupported => false;

class LocalBatchIo implements BatchIo {
  @override
  String get separator => '/';

  @override
  Future<bool> exists(String path) async => false;

  @override
  Future<void> createDir(String path) => throw UnsupportedError('batch');

  @override
  Future<Uint8List> read(String path) => throw UnsupportedError('batch');

  @override
  Future<void> write(String path, Uint8List bytes) =>
      throw UnsupportedError('batch');

  @override
  Future<int> transcode({
    required String input,
    required List<String> args,
    required String output,
  }) =>
      throw UnsupportedError('batch');
}

Future<List<BatchSource>> scanBatchFolder(
  String root, {
  required bool recursive,
}) async =>
    const [];

Future<List<BatchSource>> batchSourcesFromPaths(List<String> paths) async =>
    const [];

Future<void> revealBatchFolder(String path) async {}
