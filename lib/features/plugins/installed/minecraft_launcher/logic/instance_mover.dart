import 'dart:io';

import '../../../../../l10n/current_l.dart';

/// A move that did not go through. [restored] tells whether every file is
/// back in [path]; if not, some are still in the new instance's folder, which
/// must then be kept.
class InstanceMoveException implements Exception {
  const InstanceMoveException(this.path, {required this.restored});
  final String path;
  final bool restored;

  @override
  String toString() => restored
      ? currentL.mcImportMoveFailed(path)
      : currentL.mcImportMovePartly(path);
}

/// Moves a game folder's contents into or out of luma, all or nothing: a player's
/// worlds are in there, and there is no second copy to fall back on.
class InstanceMover {
  const InstanceMover._();

  /// Moves everything in [from] except the top-level names in [skip] into
  /// the empty folder [to]. Files in [disabledMods] become
  /// `mods/<file>.disabled`. On one drive the folders are renamed, which
  /// takes no extra space. Across drives everything is copied first, and the
  /// originals go only once every copy is complete. [canRename] overrides
  /// that check in tests.
  ///
  /// [onInPlace] runs once every file is in [to], before any original goes.
  static Future<void> move({
    required Directory from,
    required Directory to,
    required Set<String> skip,
    Directory? disabledMods,
    void Function(String status, double? fraction)? onStatus,
    Future<void> Function()? onInPlace,
    bool? canRename,
  }) async {
    onStatus?.call(currentL.mcImportMoving, null);
    final plan = <(FileSystemEntity, String)>[];
    try {
      await for (final entity in from.list(followLinks: false)) {
        final name = _name(entity);
        if (!skip.contains(name)) plan.add((entity, _join(to, name)));
      }
      if (disabledMods != null && await disabledMods.exists()) {
        final mods = Directory(_join(to, 'mods'));
        await for (final entity in disabledMods.list(followLinks: false)) {
          if (entity is! File) continue;
          final name = _name(entity);
          final target = name.endsWith('.disabled') ? name : '$name.disabled';
          // Already in the mods folder: that one stays, and so does this.
          if (await File(_join(_child(from, 'mods'), target)).exists()) {
            continue;
          }
          plan.add((entity, _join(mods, target)));
        }
      }
      canRename ??= await _sameDrive(from, to);
    } on FileSystemException {
      throw InstanceMoveException(from.path, restored: true);
    }
    if (canRename) {
      await _rename(from, plan);
      await onInPlace?.call();
    } else {
      await _copyThenDelete(from, plan, onStatus, onInPlace);
    }
  }

  static String _name(FileSystemEntity entity) =>
      entity.path.split(Platform.pathSeparator).last;

  static String _join(Directory dir, String name) =>
      '${dir.path}${Platform.pathSeparator}$name';

  static Directory _child(Directory dir, String name) =>
      Directory(_join(dir, name));

  /// Whether a file can be renamed from one folder to the other, tried with
  /// an empty one: drive letters say nothing about junctions and mounts.
  static Future<bool> _sameDrive(Directory from, Directory to) async {
    const name = '.luma-move-check';
    final probe = await File(_join(from, name)).create();
    try {
      final moved = await probe.rename(_join(to, name));
      await moved.delete();
      return true;
    } on FileSystemException {
      if (await probe.exists()) await probe.delete();
      return false;
    }
  }

  static Future<void> _rename(
    Directory from,
    List<(FileSystemEntity, String)> plan,
  ) async {
    final moved = <(FileSystemEntity, String)>[];
    try {
      for (final (entity, target) in plan) {
        await File(target).parent.create(recursive: true);
        moved.add((await entity.rename(target), entity.path));
      }
    } on FileSystemException {
      // Windows refuses to rename a folder while the game has a file in it
      // open.
      var restored = true;
      for (final (entity, original) in moved.reversed) {
        try {
          await entity.rename(original);
        } on FileSystemException {
          restored = false;
        }
      }
      throw InstanceMoveException(from.path, restored: restored);
    }
  }

  static Future<void> _copyThenDelete(
    Directory from,
    List<(FileSystemEntity, String)> plan,
    void Function(String status, double? fraction)? onStatus,
    Future<void> Function()? onInPlace,
  ) async {
    final files = <(File, String)>[];
    try {
      for (final (entity, target) in plan) {
        if (entity is File) files.add((entity, target));
        if (entity is! Directory) continue;
        await for (final child in entity.list(
          recursive: true,
          followLinks: false,
        )) {
          if (child is! File) continue;
          files.add((
            child,
            '$target${child.path.substring(entity.path.length)}',
          ));
        }
      }
      for (var i = 0; i < files.length; i++) {
        final (file, target) = files[i];
        await File(target).parent.create(recursive: true);
        final copy = await file.copy(target);
        if (await copy.length() != await file.length()) {
          throw FileSystemException('Incomplete copy', target);
        }
        if (i % 25 == 0 || i == files.length - 1) {
          onStatus?.call(
            currentL.mcImportCopying('${i + 1}', '${files.length}'),
            (i + 1) / files.length,
          );
        }
      }
    } on FileSystemException {
      throw InstanceMoveException(from.path, restored: true);
    }

    await onInPlace?.call();
    onStatus?.call(currentL.mcImportMoving, null);
    for (final (file, _) in files) {
      try {
        await file.delete();
      } on FileSystemException {
        // Still open somewhere. luma has its copy, so only space is lost.
      }
    }
    for (final (entity, _) in plan) {
      if (entity is Directory) await _deleteEmpty(entity);
    }
  }

  /// Deletes [dir] and the folders in it as far as they are empty.
  static Future<void> _deleteEmpty(Directory dir) async {
    try {
      await for (final child in dir.list(followLinks: false)) {
        if (child is Directory) await _deleteEmpty(child);
      }
      await dir.delete();
    } on FileSystemException {
      // Something is left in it, so it stays.
    }
  }
}
