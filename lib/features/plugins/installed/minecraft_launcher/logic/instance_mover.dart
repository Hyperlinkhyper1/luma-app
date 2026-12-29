import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../../../l10n/current_l.dart';
import 'safe_copy.dart';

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

  /// Where [finish] and the hand-over put a file whose place is taken.
  static const asideFolder = '.luma-set-aside';

  /// Moves everything in [from] except the top-level names in [skip] into
  /// [to], where none of those names may exist yet. Files in [disabledMods]
  /// become `mods/<file>.disabled`. On one drive the folders are renamed,
  /// which takes no extra space. Across drives everything is copied first, and
  /// the originals go only once every copy was compared with its original.
  /// [canRename] overrides that check in tests.
  ///
  /// [onInPlace] runs once every file is in [to], before any original goes.
  /// When it fails, so does the move.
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
      await _planDisabled(from, to, disabledMods, plan);
    } on FileSystemException {
      throw InstanceMoveException(from.path, restored: true);
    }
    await _carry(from, to, plan, onStatus, onInPlace, canRename);
  }

  /// Completes a [move] that was cut off, so that everything is in [to]
  /// again. Whatever is only in [from] moves. A file that is in both the same
  /// goes from [from]. When they differ both stay: a world gets a name of its
  /// own, another file goes to [asideFolder].
  static Future<void> finish({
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
    final spare = <File>[];
    final folders = <Directory>[];
    try {
      final aside = Directory(
        _join(
          _child(to, asideFolder),
          '${DateTime.now().millisecondsSinceEpoch}',
        ),
      );
      await for (final entity in from.list(followLinks: false)) {
        if (skip.contains(_name(entity))) continue;
        if (entity is Directory) folders.add(entity);
        await _compare(
          entity,
          to,
          aside,
          plan,
          spare,
          areWorlds: _name(entity).toLowerCase() == 'saves',
        );
      }
      await _planDisabled(from, to, disabledMods, plan);
    } on FileSystemException {
      throw InstanceMoveException(from.path, restored: true);
    }
    await _carry(from, to, plan, onStatus, onInPlace, canRename);
    for (final file in spare) {
      await SafeCopy.deleteQuietly(file);
    }
    for (final folder in folders) {
      await _deleteEmpty(folder);
    }
  }

  /// Decides where [entity] goes in the folder [to]. [areWorlds] tells that
  /// the folders in it are worlds, which are never mixed: files of two
  /// moments make a broken one.
  static Future<void> _compare(
    FileSystemEntity entity,
    Directory to,
    Directory aside,
    List<(FileSystemEntity, String)> plan,
    List<File> spare, {
    bool areWorlds = false,
  }) async {
    final name = _name(entity);
    if (entity is File && name.endsWith(SafeCopy.partial)) {
      spare.add(entity);
      return;
    }
    final target = _join(to, name);
    switch ((entity, await FileSystemEntity.type(target, followLinks: false))) {
      case (_, FileSystemEntityType.notFound):
        plan.add((entity, target));
      case (final Directory folder, FileSystemEntityType.directory):
        await for (final child in folder.list(followLinks: false)) {
          final there = Directory(_join(Directory(target), _name(child)));
          if (areWorlds && child is Directory && await _differs(child, there)) {
            plan.add((child, await _freeName(there.path)));
          } else {
            await _compare(
              child,
              Directory(target),
              _child(aside, name),
              plan,
              spare,
            );
          }
        }
      case (final File file, FileSystemEntityType.file)
          when await SafeCopy.isStartOf(file, File(target)):
        spare.add(file);
      default:
        plan.add((entity, _join(aside, name)));
    }
  }

  /// Whether a file of [world] is another one in [there].
  static Future<bool> _differs(Directory world, Directory there) async {
    await for (final file in world.list(recursive: true, followLinks: false)) {
      if (file is! File || file.path.endsWith(SafeCopy.partial)) continue;
      final other = File(
        '${there.path}${file.path.substring(world.path.length)}',
      );
      if (await SafeCopy.exists(other.path) &&
          !(await other.exists() && await SafeCopy.isStartOf(file, other))) {
        return true;
      }
    }
    return false;
  }

  static Future<String> _freeName(String path) async {
    for (var n = 2; ; n++) {
      if (!await SafeCopy.exists('$path ($n)')) return '$path ($n)';
    }
  }

  static Future<void> _planDisabled(
    Directory from,
    Directory to,
    Directory? disabledMods,
    List<(FileSystemEntity, String)> plan,
  ) async {
    if (disabledMods == null || !await disabledMods.exists()) return;
    await for (final entity in disabledMods.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = _name(entity);
      final target = name.endsWith('.disabled') ? name : '$name.disabled';
      // Already in the mods folder: that one stays, and so does this.
      if (await SafeCopy.exists(_join(_child(from, 'mods'), target)) ||
          await SafeCopy.exists(_join(_child(to, 'mods'), target))) {
        continue;
      }
      plan.add((entity, _join(_child(to, 'mods'), target)));
    }
  }

  static Future<void> _carry(
    Directory from,
    Directory to,
    List<(FileSystemEntity, String)> plan,
    void Function(String status, double? fraction)? onStatus,
    Future<void> Function()? onInPlace,
    bool? canRename,
  ) async {
    try {
      canRename ??= await _sameDrive(from, to) && !await _hasFixedLinks(from, plan);
    } on FileSystemException {
      throw InstanceMoveException(from.path, restored: true);
    }
    if (canRename) {
      await _rename(from, plan, onInPlace);
    } else {
      await _copyThenDelete(from, to, plan, onStatus, onInPlace);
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

  /// Whether a link would point to nothing after a rename. A copy makes such
  /// links again.
  static Future<bool> _hasFixedLinks(
    Directory from,
    List<(FileSystemEntity, String)> plan,
  ) async {
    for (final link in (await _contents(plan)).links) {
      final raw = await link.$1.target();
      if (p.isAbsolute(raw) == p.isWithin(from.path, _aim(link.$1, raw))) {
        return true;
      }
    }
    return false;
  }

  static String _aim(Link link, String raw) =>
      p.normalize(p.isAbsolute(raw) ? raw : p.join(link.parent.path, raw));

  static Future<_Contents> _contents(
    List<(FileSystemEntity, String)> plan,
  ) async {
    final found = _Contents();
    for (final (entity, target) in plan) {
      found.add(entity, target);
      if (entity is! Directory) continue;
      await for (final child in entity.list(
        recursive: true,
        followLinks: false,
      )) {
        found.add(child, '$target${child.path.substring(entity.path.length)}');
      }
    }
    return found;
  }

  static Future<void> _rename(
    Directory from,
    List<(FileSystemEntity, String)> plan,
    Future<void> Function()? onInPlace,
  ) async {
    final moved = <(FileSystemEntity, String)>[];
    try {
      for (final (entity, target) in plan) {
        await File(target).parent.create(recursive: true);
        moved.add((await SafeCopy.rename(entity, target), entity.path));
      }
      await onInPlace?.call();
    } catch (_) {
      // Windows refuses to rename a folder while the game has a file in it
      // open.
      var restored = true;
      for (final (entity, original) in moved.reversed) {
        try {
          await SafeCopy.rename(entity, original);
        } on FileSystemException {
          restored = false;
        }
      }
      throw InstanceMoveException(from.path, restored: restored);
    }
  }

  static Future<void> _copyThenDelete(
    Directory from,
    Directory to,
    List<(FileSystemEntity, String)> plan,
    void Function(String status, double? fraction)? onStatus,
    Future<void> Function()? onInPlace,
  ) async {
    final _Contents all;
    final copied = <String, FileStat>{};
    final made = <FileSystemEntity>[];
    try {
      all = await _contents(plan);
      for (final (_, target) in [...all.folders, ...all.files, ...all.links]) {
        await _makeFolder(Directory(target).parent, made);
      }
      for (final (_, target) in all.folders) {
        await _makeFolder(Directory(target), made);
      }
      for (final (i, (file, target)) in all.files.indexed) {
        copied[file.path] = await SafeCopy.copy(file, target, flush: true);
        made.add(File(target));
        if (i % 25 == 0 || i == all.files.length - 1) {
          onStatus?.call(
            currentL.mcImportCopying('${i + 1}', '${all.files.length}'),
            (i + 1) / all.files.length,
          );
        }
      }
      for (final (link, target) in all.links) {
        final aim = _aim(link, await link.target());
        await Link(target).create(
          p.isWithin(from.path, aim)
              ? p.join(to.path, p.relative(aim, from: from.path))
              : aim,
        );
        made.add(Link(target));
      }
      // Copying can take minutes, in which something may have written there.
      final now = await _contents(plan);
      if (now.files.length != all.files.length ||
          now.links.length != all.links.length) {
        throw FileSystemException('Changed while it was copied', from.path);
      }
      for (final (file, _) in now.files) {
        final before = copied[file.path];
        if (before == null || SafeCopy.changed(before, await file.stat())) {
          throw FileSystemException('Changed while it was copied', file.path);
        }
      }
      await onInPlace?.call();
    } catch (_) {
      for (final entity in made.reversed) {
        await SafeCopy.deleteQuietly(entity);
      }
      throw InstanceMoveException(from.path, restored: true);
    }

    onStatus?.call(currentL.mcImportMoving, null);
    for (final (file, _) in all.files) {
      if (SafeCopy.changed(copied[file.path]!, await file.stat())) continue;
      // Still open somewhere: luma has its copy, so only space is lost.
      await SafeCopy.deleteQuietly(file);
    }
    for (final (link, _) in all.links) {
      await SafeCopy.deleteQuietly(link);
    }
    for (final (entity, _) in plan) {
      if (entity is Directory) await _deleteEmpty(entity);
    }
  }

  static Future<void> _makeFolder(
    Directory dir,
    List<FileSystemEntity> made,
  ) async {
    if (await dir.exists()) return;
    await _makeFolder(dir.parent, made);
    await dir.create();
    made.add(dir);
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

/// What is about to move, down to the last file, and where it goes.
class _Contents {
  final files = <(File, String)>[];
  final folders = <(Directory, String)>[];
  final links = <(Link, String)>[];

  void add(FileSystemEntity entity, String target) {
    switch (entity) {
      case final Directory folder:
        folders.add((folder, target));
      case final Link link:
        links.add((link, target));
      case final File file:
        files.add((file, target));
    }
  }
}
