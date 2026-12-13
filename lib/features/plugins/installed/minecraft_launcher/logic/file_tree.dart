import 'dart:io';

/// Every file below [root]. A folder that can't be opened (too long a path,
/// held by the game) is skipped instead of ending the walk.
Iterable<File> walkFiles(Directory root) sync* {
  final List<FileSystemEntity> children;
  try {
    children = root.listSync(followLinks: false);
  } on FileSystemException {
    return;
  }
  for (final child in children) {
    if (child is File) {
      yield child;
    } else if (child is Directory) {
      yield* walkFiles(child);
    }
  }
}

int treeSize(Directory root) {
  var total = 0;
  for (final file in walkFiles(root)) {
    try {
      total += file.lengthSync();
    } on FileSystemException {
      continue;
    }
  }
  return total;
}

String formatBytes(int bytes) {
  if (bytes < 1024 * 1024) return '${(bytes / 1024).ceil()} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
}
