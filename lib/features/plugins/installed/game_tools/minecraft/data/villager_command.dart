import 'dart:convert';

import 'mc_text.dart';

/// How a Java version writes items and text inside a command.
enum McCommandEra {
  /// 1.21.5 and up, 26.x included: text is plain SNBT.
  current('1.21.5 – 26.x'),

  /// Item components, but text still as a quoted JSON string.
  components('1.20.5 – 1.21.4'),

  /// Items with a `tag`.
  tags('1.16 – 1.20.4');

  const McCommandEra(this.label);
  final String label;
}

const kMcProfessions = [
  'armorer', 'butcher', 'cartographer', 'cleric', 'farmer', 'fisherman',
  'fletcher', 'leatherworker', 'librarian', 'mason', 'shepherd', 'toolsmith',
  'weaponsmith', 'nitwit', 'none',
];

const kMcVillagerTypes = [
  'plains', 'desert', 'jungle', 'savanna', 'snow', 'swamp', 'taiga',
];

/// A level past Master. The game shows no rank for it and never adds trades
/// of its own.
const kMcLevelLocked = 99;

/// One trade of a custom villager.
class McVillagerOffer {
  McVillagerOffer({
    this.buy = 'emerald',
    this.buyCount = 1,
    this.buyB = '',
    this.buyBCount = 1,
    this.sell = 'diamond',
    this.sellCount = 1,
    this.sellName = '',
    this.sellLore = '',
    this.sellColor,
    Map<String, int>? enchantments,
    this.maxUses = 12,
    this.xp = 1,
    this.rewardXp = true,
    this.priceMultiplier = 0.05,
    this.demand = 0,
    this.specialPrice = 0,
  }) : enchantments = enchantments ?? {};

  String buy;
  int buyCount;

  /// The optional second price; empty for none.
  String buyB;
  int buyBCount;
  String sell;
  int sellCount;
  String sellName;

  /// One lore line per line of text.
  String sellLore;

  /// Dye colour for leather armour, as RGB.
  int? sellColor;
  final Map<String, int> enchantments;
  int maxUses;

  /// What the villager itself gains towards its next level.
  int xp;

  /// Whether the player gets experience orbs.
  bool rewardXp;
  double priceMultiplier;
  int demand;

  /// Added to the first price; negative is a discount.
  int specialPrice;

  McVillagerOffer copy() => McVillagerOffer(
    buy: buy,
    buyCount: buyCount,
    buyB: buyB,
    buyBCount: buyBCount,
    sell: sell,
    sellCount: sellCount,
    sellName: sellName,
    sellLore: sellLore,
    sellColor: sellColor,
    enchantments: {...enchantments},
    maxUses: maxUses,
    xp: xp,
    rewardXp: rewardXp,
    priceMultiplier: priceMultiplier,
    demand: demand,
    specialPrice: specialPrice,
  );
}

class McVillagerEffect {
  McVillagerEffect(this.id, {this.level = 1, this.seconds = 0, this.particles = true});

  String id;
  int level;

  /// 0 lasts for ever.
  int seconds;
  bool particles;
}

class McVillagerSpec {
  McVillagerSpec({List<McVillagerOffer>? offers, List<McVillagerEffect>? effects})
    : offers = offers ?? [McVillagerOffer()],
      effects = effects ?? [];

  String name = '';
  String profession = 'librarian';
  String type = 'plains';
  int level = kMcLevelLocked;
  bool noAi = false;
  bool silent = false;
  bool invulnerable = false;
  bool persistent = true;
  String position = '~ ~ ~';

  /// Degrees, 0 facing south and 90 west; null leaves it to the game.
  int? yaw;
  final List<McVillagerOffer> offers;
  final List<McVillagerEffect> effects;
}

String _ns(String id) => id.contains(':') ? id : 'minecraft:$id';

String _quoted(String text) =>
    "'${text.replaceAll(r'\', r'\\').replaceAll("'", r"\'")}'";

/// Lore and item names are italic unless told otherwise, so they say so.
String _itemText(String text) =>
    mcComponentJson([McTextSpan(text: text)], explicitItalic: true);

/// The `/summon` command for [v].
String mcVillagerCommand(McVillagerSpec v, McCommandEra era) {
  String text(String json) => era == McCommandEra.current ? json : _quoted(json);

  String item(String id, int count, [McVillagerOffer? sell]) {
    final lore = [
      if (sell != null)
        for (final l in const LineSplitter().convert(sell.sellLore))
          if (l.trim().isNotEmpty) text(_itemText(l)),
    ];
    final named = sell != null && sell.sellName.trim().isNotEmpty;
    final color = sell?.sellColor;
    final enchants = sell?.enchantments ?? const <String, int>{};
    // Books only work in an anvil when the enchantment is stored in them.
    final book = _ns(id) == 'minecraft:enchanted_book';

    if (era == McCommandEra.tags) {
      final display = [
        if (named) 'Name:${text(_itemText(sell.sellName.trim()))}',
        if (lore.isNotEmpty) 'Lore:[${lore.join(',')}]',
        if (color != null) 'color:$color',
      ];
      final tag = [
        if (display.isNotEmpty) 'display:{${display.join(',')}}',
        if (enchants.isNotEmpty)
          '${book ? 'StoredEnchantments' : 'Enchantments'}:['
              '${enchants.entries.map((e) => '{id:"${_ns(e.key)}",lvl:${e.value}s}').join(',')}]',
      ];
      return '{id:"${_ns(id)}",Count:${count}b${tag.isEmpty ? '' : ',tag:{${tag.join(',')}}'}}';
    }

    final levels = enchants.entries.map((e) => '"${_ns(e.key)}":${e.value}').join(',');
    final wrapped = era == McCommandEra.components;
    final components = [
      if (named) '"minecraft:custom_name":${text(_itemText(sell.sellName.trim()))}',
      if (lore.isNotEmpty) '"minecraft:lore":[${lore.join(',')}]',
      if (color != null) '"minecraft:dyed_color":${wrapped ? '{rgb:$color}' : '$color'}',
      if (enchants.isNotEmpty)
        '"minecraft:${book ? 'stored_enchantments' : 'enchantments'}":'
            '${wrapped ? '{levels:{$levels}}' : '{$levels}'}',
    ];
    return '{id:"${_ns(id)}",count:$count'
        '${components.isEmpty ? '' : ',components:{${components.join(',')}}'}}';
  }

  String offer(McVillagerOffer o) => '{${[
    'buy:${item(o.buy, o.buyCount)}',
    if (o.buyB.trim().isNotEmpty) 'buyB:${item(o.buyB, o.buyBCount)}',
    'sell:${item(o.sell, o.sellCount, o)}',
    'maxUses:${o.maxUses}',
    'uses:0',
    'xp:${o.xp}',
    'rewardExp:${o.rewardXp ? 1 : 0}b',
    'priceMultiplier:${o.priceMultiplier}f',
    if (o.demand != 0) 'demand:${o.demand}',
    if (o.specialPrice != 0) 'specialPrice:${o.specialPrice}',
  ].join(',')}}';

  // A level 1 villager with no experience drops its profession as soon as it
  // finds no workstation, trades and all.
  final xp = switch (v.level) { 1 => 1, 2 => 10, 3 => 70, 4 => 150, 5 => 250, _ => 0 };
  final nbt = [
    'VillagerData:{profession:"${_ns(v.profession)}",level:${v.level},type:"${_ns(v.type)}"}',
    if (xp > 0) 'Xp:$xp',
    if (v.name.trim().isNotEmpty)
      'CustomName:${text(mcComponentJson([McTextSpan(text: v.name.trim())]))}',
    if (v.noAi) 'NoAI:1b',
    if (v.silent) 'Silent:1b',
    if (v.invulnerable) 'Invulnerable:1b',
    if (v.persistent) 'PersistenceRequired:1b',
    if (v.yaw != null) 'Rotation:[${v.yaw}f,0f]',
    if (v.effects.isNotEmpty && era != McCommandEra.tags)
      'active_effects:[${v.effects.map((e) => '{id:"${_ns(e.id)}",amplifier:${e.level - 1},'
          'duration:${e.seconds == 0 ? -1 : e.seconds * 20},show_particles:${e.particles ? 1 : 0}b}').join(',')}]',
    'Offers:{Recipes:[${v.offers.map(offer).join(',')}]}',
  ];
  return '/summon minecraft:villager ${v.position} {${nbt.join(',')}}';
}
