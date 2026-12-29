import 'dart:ffi';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:win32/win32.dart';

import '../data/minecraft_launcher_database.dart';
import 'mc_paths.dart';
import 'piston_meta_client.dart';

/// A graphics card as the system lists it.
class GraphicsCard {
  const GraphicsCard({required this.memoryMb, required this.isNvidia});

  /// Memory of its own. 0 when the system names none, as with graphics that
  /// are part of the processor.
  final int memoryMb;
  final bool isNvidia;
}

/// Java arguments that keep a game from taking more memory than it needs. They
/// go before the player's own arguments, so the player's win.
class MemoryArguments {
  const MemoryArguments._();

  static const voxyBuffer = '-Dvoxy.geometryBufferSizeOverrideMB=';

  /// What of Mojang's own suggestions saves memory. The rest of that list
  /// takes more of it: ZGC, and touching the whole heap at the start.
  static const _saving = {
    '-XX:+UseCompactObjectHeaders',
    '-XX:+UseStringDeduplication',
  };

  /// From here on Voxy's 4 GB fits on the card next to the game.
  static const _roomyCardMb = 12000;
  static const _smallestBufferMb = 1024;

  /// The graphics cards to assume instead of the ones in this computer.
  @visibleForTesting
  static List<GraphicsCard>? cards;

  /// Without [detail] only what every Java accepts.
  static Future<List<String>> forLaunch(
    VersionDetail? detail,
    McInstance instance,
  ) async => [
    if (detail != null) ...ofVersion(detail, ownJava: instance.javaPath != null),
    if (await _hasVoxy(instance.id))
      if (voxyBufferMb(cards ?? _cards()) case final int size)
        '$voxyBuffer$size',
  ];

  /// [instance] as another launcher should get it. Which Java that launcher
  /// uses is only known for Mojang's own, so any other goes without [detail].
  static Future<McInstance> addedTo(
    McInstance instance, {
    VersionDetail? detail,
  }) async {
    final own = instance.jvmArgs?.trim() ?? '';
    final all = [
      ...await forLaunch(detail, instance),
      if (own.isNotEmpty) own,
    ];
    return instance.copyWith(
      jvmArgs: Value(all.isEmpty ? null : all.join(' ')),
    );
  }

  /// Java refuses to start with an option it doesn't know, so these only go to
  /// the Java that Mojang wrote the list for.
  static List<String> ofVersion(VersionDetail detail, {required bool ownJava}) {
    if (ownJava) return const [];
    final suggested = {
      for (final entry in detail.defaultUserJvmArguments)
        if (entry is String)
          entry
        else if (entry is Map && entry['rules'] == null)
          ...switch (entry['value']) {
            final List values => values.whereType<String>(),
            final String value => [value],
            _ => const <String>[],
          },
    };
    return _saving.where(suggested.contains).toList();
  }

  /// How much Voxy may set aside for distant terrain, or null to leave that to
  /// Voxy. It only knows how much is free on an NVIDIA card. On any other it
  /// takes 4 GB, and what a small card has no room for ends up in the
  /// computer's own memory, where it stays for as long as the game runs.
  static int? voxyBufferMb(List<GraphicsCard> cards) {
    if (cards.isEmpty) return null;
    final card = cards.reduce(
      (a, b) =>
          b.memoryMb > a.memoryMb || (b.memoryMb == a.memoryMb && b.isNvidia)
          ? b
          : a,
    );
    if (card.isNvidia || card.memoryMb >= _roomyCardMb) return null;
    final size = card.memoryMb ~/ 8;
    return size < _smallestBufferMb ? _smallestBufferMb : size;
  }

  static Future<bool> _hasVoxy(String instanceId) async {
    try {
      final mods = await McPaths.instanceSubDir(instanceId, 'mods');
      return await mods.list().any((file) => isVoxy(file.path));
    } on FileSystemException {
      return false;
    }
  }

  static bool isVoxy(String path) => RegExp(
    r'^voxy[-_+ .\d].*\.jar$',
    caseSensitive: false,
  ).hasMatch(path.split(RegExp(r'[\\/]')).last);

  static const _displayAdapters =
      r'SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}';

  static List<GraphicsCard> _cards() => Platform.isWindows
      ? _windowsCards()
      : Platform.isLinux
      ? linuxCards(Directory('/sys/class/drm'))
      : const [];

  /// The cards in [drm], where only AMD's driver tells how much memory a card
  /// has. An Intel card with memory of its own counts as one without.
  static List<GraphicsCard> linuxCards(Directory drm) {
    String? read(String path) {
      try {
        return File(path).readAsStringSync().trim();
      } on FileSystemException {
        return null;
      }
    }

    try {
      return [
        for (final entry in drm.listSync())
          if (RegExp(r'[\\/]card\d+$').hasMatch(entry.path))
            if (read('${entry.path}/device/vendor') case final String vendor)
              GraphicsCard(
                memoryMb:
                    (int.tryParse(
                          read('${entry.path}/device/mem_info_vram_total') ??
                              '',
                        ) ??
                        0) ~/
                    (1024 * 1024),
                isNvidia: vendor.toLowerCase() == '0x10de',
              ),
      ];
    } on FileSystemException {
      return const [];
    }
  }

  static List<GraphicsCard> _windowsCards() {
    return using((arena) {
      final size = arena<Uint64>();
      final id = arena<Uint16>(512).cast<Utf16>();
      final length = arena<Uint32>();
      final cards = <GraphicsCard>[];
      for (var i = 0; i < 16; i++) {
        final key = '$_displayAdapters\\${'$i'.padLeft(4, '0')}'.toNativeUtf16(
          allocator: arena,
        );
        length.value = 1024;
        final named = RegGetValue(
          HKEY_LOCAL_MACHINE,
          key,
          'MatchingDeviceId'.toNativeUtf16(allocator: arena),
          RRF_RT_REG_SZ,
          nullptr,
          id,
          length,
        );
        // Others are screens of programs, such as a remote desktop.
        if (named != ERROR_SUCCESS) continue;
        final device = id.toDartString().toUpperCase();
        if (!device.startsWith(r'PCI\')) continue;
        length.value = sizeOf<Uint64>();
        final sized = RegGetValue(
          HKEY_LOCAL_MACHINE,
          key,
          'HardwareInformation.qwMemorySize'.toNativeUtf16(allocator: arena),
          RRF_RT_REG_QWORD,
          nullptr,
          size,
          length,
        );
        cards.add(
          GraphicsCard(
            memoryMb: sized == ERROR_SUCCESS
                ? size.value ~/ (1024 * 1024)
                : 0,
            isNvidia: device.contains('VEN_10DE'),
          ),
        );
      }
      return cards;
    });
  }
}
