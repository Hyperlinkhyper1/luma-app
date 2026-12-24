import 'dart:io';

/// Whether a program with one of these file names is running. Always false
/// outside Windows, where luma only starts games itself.
Future<bool> isProcessRunning(Set<String> names) async {
  if (!Platform.isWindows) return false;
  final result = await Process.run('tasklist', ['/FO', 'CSV', '/NH']);
  return '${result.stdout}'.toLowerCase().split('\n').any((line) {
    final name = line.split(',').first.replaceAll('"', '').trim();
    return names.contains(name);
  });
}

/// Whether a Java program was started with one of [texts] in its arguments,
/// for launchers whose own process is just `javaw.exe`.
Future<bool> isJavaRunningWith(Set<String> texts) async {
  if (!Platform.isWindows) return false;
  final result = await Process.run('powershell', [
    '-NoProfile',
    '-NonInteractive',
    '-Command',
    'Get-CimInstance Win32_Process -Filter "Name=\'javaw.exe\' OR '
        'Name=\'java.exe\'" | ForEach-Object { \$_.CommandLine }',
  ]);
  final running = '${result.stdout}'.toLowerCase();
  return texts.any((text) => running.contains(text.toLowerCase()));
}
