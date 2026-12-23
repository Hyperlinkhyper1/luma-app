import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../mc_paths.dart';
import 'cosmetics.dart';

@immutable
class WornItem {
  const WornItem(this.id, this.variant, {this.hand});

  static WornItem? fromJson(CosmeticSlot slot, Object? json) => switch (json) {
    {'id': final String id, 'variant': final String variant} => WornItem(
      id,
      variant,
      hand: slot == CosmeticSlot.gloves
          ? GloveHand.values.asNameMap()[json['hand']]
          : null,
    ),
    _ => null,
  };

  final String id;
  final String variant;

  /// The only hand gloves are on. Null for both, and for everything else.
  final GloveHand? hand;

  Map<String, Object> toJson() => {
    'id': id,
    'variant': variant,
    if (hand case final GloveHand hand) 'hand': hand.name,
  };

  @override
  bool operator ==(Object other) =>
      other is WornItem &&
      other.id == id &&
      other.variant == variant &&
      other.hand == hand;

  @override
  int get hashCode => Object.hash(id, variant, hand);
}

/// Cosmetics put together, one for each place at most.
@immutable
class Outfit {
  const Outfit({required this.id, this.name = '', this.worn = const {}});

  static Outfit? fromJson(Object? json) {
    if (json is! Map || json['id'] is! String) return null;
    return Outfit(
      id: json['id'] as String,
      name: json['name'] is String ? json['name'] as String : '',
      worn: {
        if (json['worn'] case final Map<dynamic, dynamic> worn)
          for (final slot in CosmeticSlot.values)
            slot: ?WornItem.fromJson(slot, worn[slot.name]),
      },
    );
  }

  final String id;

  /// Empty until the user gives it one.
  final String name;
  final Map<CosmeticSlot, WornItem> worn;

  Outfit copyWith({
    String? id,
    String? name,
    Map<CosmeticSlot, WornItem>? worn,
  }) => Outfit(
    id: id ?? this.id,
    name: name ?? this.name,
    worn: worn ?? this.worn,
  );

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'worn': {
      for (final MapEntry(key: slot, value: item) in worn.entries)
        slot.name: item.toJson(),
    },
  };
}

/// The outfits, which one is worn, and the emotes on the wheel.
@immutable
class Wardrobe {
  const Wardrobe({
    this.outfits = const [Outfit(id: 'first')],
    this.activeId = 'first',
    this.wheel = defaultWheel,
  });

  factory Wardrobe.fromJson(Map<String, dynamic> json) {
    final outfits = [
      if (json['outfits'] case final List<dynamic> saved)
        for (final outfit in saved) ?Outfit.fromJson(outfit),
    ];
    if (outfits.isEmpty) outfits.add(const Outfit(id: 'first'));
    final active = json['active'];
    final wheel = json['wheel'];
    return Wardrobe(
      outfits: outfits,
      activeId: outfits.any((o) => o.id == active)
          ? active as String
          : outfits.first.id,
      wheel: wheel is! List
          ? defaultWheel
          : [
              for (var i = 0; i < wheelSize; i++)
                i < wheel.length && wheel[i] is String
                    ? wheel[i] as String
                    : null,
            ],
    );
  }

  static const wheelSize = 8;
  static const mostOutfits = 24;

  /// Empty, because emotes are bought first.
  static const List<String?> defaultWheel = [
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
  ];

  final List<Outfit> outfits;
  final String activeId;

  /// [wheelSize] places, clockwise from the top; null where there is none.
  final List<String?> wheel;

  Outfit get active => outfits.firstWhere((o) => o.id == activeId);
  int get activeIndex => outfits.indexWhere((o) => o.id == activeId);

  Wardrobe copyWith({
    List<Outfit>? outfits,
    String? activeId,
    List<String?>? wheel,
  }) => Wardrobe(
    outfits: outfits ?? this.outfits,
    activeId: activeId ?? this.activeId,
    wheel: wheel ?? this.wheel,
  );

  Map<String, Object> toJson() => {
    'version': 1,
    'active': activeId,
    'outfits': [for (final outfit in outfits) outfit.toJson()],
    'wheel': wheel,
  };
}

/// Keeps the [Wardrobe] in `minecraft/wardrobe.json`. A running game reads
/// the same file and changes clothes when it changes, so it is always
/// replaced whole.
class WardrobeStore extends ChangeNotifier {
  WardrobeStore();
  static final WardrobeStore instance = WardrobeStore();

  Wardrobe _value = const Wardrobe();
  Future<Wardrobe>? _loading;
  Future<void> _pendingWrite = Future.value();

  Wardrobe get value => _value;

  /// Done once every change so far is on disk.
  Future<void> get saved => _pendingWrite;

  static Future<File> file() async {
    final root = await McPaths.root();
    return File('${root.path}${Platform.pathSeparator}wardrobe.json');
  }

  Future<Wardrobe> load() => _loading ??= () async {
    try {
      final saved = await file();
      if (await saved.exists()) {
        final json = jsonDecode(await saved.readAsString());
        if (json is Map<String, dynamic>) _value = Wardrobe.fromJson(json);
      }
    } catch (_) {
      // An unreadable file starts over with an empty outfit.
    }
    notifyListeners();
    return _value;
  }();

  /// Tells what the account owns, or null while the server has not said so.
  bool Function(String id)? Function()? ownership;

  /// The file for a game that is about to start, without anything the account
  /// does not own. It is written first when
  /// nothing was changed yet, so what a new player has is decided here and
  /// not in the game as well.
  Future<File> fileForGame() async {
    await load();
    if (ownership?.call() case final owned?) keepOnly(owned);
    await saved;
    final target = await file();
    if (!await target.exists()) {
      _set(_value);
      await saved;
    }
    return target;
  }

  void _set(Wardrobe wardrobe) {
    _value = wardrobe;
    notifyListeners();
    final json = jsonEncode(wardrobe.toJson());
    _pendingWrite = _pendingWrite.then((_) async {
      try {
        final target = await file();
        final fresh = File('${target.path}.tmp');
        await fresh.writeAsString(json, flush: true);
        await fresh.rename(target.path);
      } on FileSystemException {
        // The change still holds until luma closes.
      }
    });
  }

  void _setActive(Outfit outfit) => _set(
    _value.copyWith(
      outfits: [for (final o in _value.outfits) o.id == outfit.id ? outfit : o],
    ),
  );

  /// [hand] is the only one to put gloves on, both when left out.
  void wear(Cosmetic cosmetic, String variant, {GloveHand? hand}) {
    final active = _value.active;
    _setActive(
      active.copyWith(
        worn: {
          ...active.worn,
          cosmetic.slot: WornItem(
            cosmetic.id,
            cosmetic.variantOr(variant),
            hand: cosmetic.slot == CosmeticSlot.gloves ? hand : null,
          ),
        },
      ),
    );
  }

  void takeOff(CosmeticSlot slot) {
    final active = _value.active;
    _setActive(active.copyWith(worn: {...active.worn}..remove(slot)));
  }

  void takeEverythingOff() =>
      _setActive(_value.active.copyWith(worn: const {}));

  /// Drops everything the account does not own, from every outfit and the
  /// wheel. Only for an answer the server gave: nothing brings it back.
  void keepOnly(bool Function(String id) owned) {
    final keeps =
        _value.outfits.every((o) => o.worn.values.every((i) => owned(i.id))) &&
        _value.wheel.nonNulls.every(owned);
    if (keeps) return;
    _set(
      _value.copyWith(
        outfits: [
          for (final outfit in _value.outfits)
            outfit.copyWith(
              worn: {...outfit.worn}..removeWhere((_, i) => !owned(i.id)),
            ),
        ],
        wheel: [
          for (final emote in _value.wheel)
            emote != null && owned(emote) ? emote : null,
        ],
      ),
    );
  }

  void rename(String name) => _setActive(_value.active.copyWith(name: name));

  void select(String outfitId) {
    if (outfitId == _value.activeId) return;
    if (!_value.outfits.any((o) => o.id == outfitId)) return;
    _set(_value.copyWith(activeId: outfitId));
  }

  /// The outfit [by] places further, going round at the ends.
  void step(int by) {
    final outfits = _value.outfits;
    select(outfits[(_value.activeIndex + by) % outfits.length].id);
  }

  /// Adds an outfit after the others and puts it on: empty, or like the
  /// current one with [copy].
  void add({bool copy = false}) {
    if (_value.outfits.length >= Wardrobe.mostOutfits) return;
    final id = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final outfit = Outfit(id: id, worn: copy ? _value.active.worn : const {});
    _set(_value.copyWith(outfits: [..._value.outfits, outfit], activeId: id));
  }

  /// Removes the worn outfit. The last one is emptied instead.
  void removeActive() {
    final index = _value.activeIndex;
    final rest = [..._value.outfits]..removeAt(index);
    if (rest.isEmpty) {
      _setActive(Outfit(id: _value.activeId));
      return;
    }
    _set(
      _value.copyWith(
        outfits: rest,
        activeId: rest[index.clamp(0, rest.length - 1)].id,
      ),
    );
  }

  /// Puts [emote] in the first free place on the wheel. False when it is full.
  bool addToWheel(String emote) {
    if (_value.wheel.contains(emote)) return true;
    final free = _value.wheel.indexOf(null);
    if (free < 0) return false;
    _set(_value.copyWith(wheel: [..._value.wheel]..[free] = emote));
    return true;
  }

  void removeFromWheel(String emote) => _set(
    _value.copyWith(
      wheel: [for (final e in _value.wheel) e == emote ? null : e],
    ),
  );

  void swapOnWheel(int a, int b) {
    final wheel = [..._value.wheel];
    final moved = wheel[a];
    wheel[a] = wheel[b];
    wheel[b] = moved;
    _set(_value.copyWith(wheel: wheel));
  }
}
