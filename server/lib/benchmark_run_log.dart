import 'dart:convert';
import 'dart:io';

import 'benchmark_cost.dart';
import 'util.dart';

/// What finished "Add benchmark" runs really used, so the dialog's cost
/// estimate follows the bills. Kept apart from the runs themselves, which the
/// dashboard forgets after twenty.
class BenchmarkRunLog {
  BenchmarkRunLog(this.path);

  final String path;
  static const maxRuns = 3000;

  List<BenchmarkRunUsage>? _runs;
  Future<void> _tail = Future.value();

  /// Every kept run, oldest first.
  Future<List<BenchmarkRunUsage>> runs() async => _runs ??= await _read();

  Future<void> add(BenchmarkRunUsage run) => _tail = _tail.then((_) async {
        final all = [...await runs(), run];
        if (all.length > maxRuns) all.removeRange(0, all.length - maxRuns);
        _runs = all;
        try {
          await atomicWriteString(
              path,
              jsonEncode([
                for (final r in all) [r.kind, r.model, r.effort, r.output],
              ]));
        } on FileSystemException catch (e) {
          stderr.writeln('[luma] could not save the benchmark run log: $e');
        }
      });

  Future<List<BenchmarkRunUsage>> _read() async {
    try {
      return [
        for (final row in jsonDecode(await File(path).readAsString()) as List)
          if (row
              case [String kind, String model, String effort, int output])
            (kind: kind, model: model, effort: effort, output: output),
      ];
    } on FileSystemException {
      return const [];
    } catch (e) {
      stderr.writeln('[luma] could not read the benchmark run log: $e');
      return const [];
    }
  }
}
