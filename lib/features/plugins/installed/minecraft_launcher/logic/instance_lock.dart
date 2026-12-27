import 'dart:async';

/// Work on the files of one instance, one job at a time. A job must not start
/// another one for the same instance and wait for it.
class InstanceLock {
  const InstanceLock._();

  static final _busy = <String, Future<void>>{};

  static Future<T> run<T>(String instanceId, Future<T> Function() body) async {
    while (_busy.containsKey(instanceId)) {
      await _busy[instanceId];
    }
    final done = Completer<void>();
    _busy[instanceId] = done.future;
    try {
      return await body();
    } finally {
      _busy.remove(instanceId);
      done.complete();
    }
  }
}
