/// Rarity tier for Minecraft wardrobe cosmetics and emotes, ordered from most
/// common to rarest. Higher rarities always cost more Lumina.
enum LuminaRarity { common, uncommon, rare, epic, legendary }

/// The rarity tier for a wardrobe [price] in Lumina.
///
/// The bands are strictly ordered so any higher-rarity item always costs more
/// than every lower-rarity item:
/// - Common: under 200
/// - Uncommon: 200 – 349
/// - Rare: 350 – 499
/// - Epic: 500 – 799
/// - Legendary: 800+
LuminaRarity luminaRarityForPrice(int price) => switch (price) {
  >= 800 => LuminaRarity.legendary,
  >= 500 => LuminaRarity.epic,
  >= 350 => LuminaRarity.rare,
  >= 200 => LuminaRarity.uncommon,
  _ => LuminaRarity.common,
};

/// The rarity of [itemId], using [price] when supplied (e.g. from the server's
/// live price table) or [kLuminaPrices] otherwise.
LuminaRarity? luminaRarityOf(String itemId, {int? price}) {
  final cost = price ?? kLuminaPrices[itemId];
  return cost == null ? null : luminaRarityForPrice(cost);
}

/// What everything in the Minecraft wardrobe costs in Lumina, by its id in
/// `assets/minecraft_cosmetics/catalogue.json`. Buying something covers all
/// its colours.
///
/// The server and the app each have a copy of this file: change both.
/// `test/lumina_test.dart` checks that they match and that nothing in the
/// catalogue is missing.
const kLuminaPrices = <String, int>{
  // Hats
  'top_hat': 200,
  'cap': 150,
  'wizard_hat': 350,
  'crown': 500,
  'beanie': 150,
  'santa_hat': 250,
  'cat_ears': 300,
  'headphones': 300,
  'halo': 800,
  'horns': 300,
  'flower_crown': 250,
  'cowboy_hat': 250,
  'pirate_hat': 350,
  'astro_helmet': 500,
  'leaf_hat': 350,
  'vine_circlet': 250,
  'squid_hat': 450,
  'bunny_hood': 350,
  'llama_hat': 450,
  'toadstool_hat': 400,
  'chef_hat': 200,
  // Faces
  'round_glasses': 150,
  'pixel_shades': 200,
  'visor': 300,
  'moustache': 100,
  'monocle': 200,
  'kitsune_mask': 400,
  'aviator_goggles': 250,
  'half_void': 600,
  'raven_mask': 400,
  'heart_glasses': 200,
  'bubblegum': 300,
  'braided_beard': 250,
  'masquerade_mask': 350,
  'oni_mask': 450,
  // Necks
  'scarf': 200,
  'bow_tie': 100,
  'moon_pendant': 300,
  'tie': 150,
  'bandana': 150,
  'bell_collar': 200,
  // Tops
  'hoodie': 250,
  'puffer_jacket': 300,
  'trench_coat': 400,
  'varsity_jacket': 250,
  'holiday_sweater': 200,
  'knight_chestplate': 450,
  'kimono': 400,
  'voidfire_sweater': 300,
  'grotto_top': 400,
  'little_world_sweater': 500,
  'blossom_hoodie': 450,
  'lamplight_coat': 550,
  'puff_jacket': 350,
  'raincoat': 350,
  // Belts
  'gem_belt': 500,
  'tool_belt': 300,
  'potion_belt': 400,
  // Bottoms
  'cargo_trousers': 200,
  'jeans': 150,
  'pleated_skirt': 250,
  'armored_greaves': 350,
  'shorts': 150,
  'flannel_jeans': 200,
  'mottled_trousers': 100,
  'lava_trousers': 500,
  'obsidian_trousers': 400,
  'kitten_pyjamas': 500,
  'koi_trousers': 400,
  // Boots
  'sneakers': 200,
  'leather_boots': 200,
  'winged_boots': 450,
  'bunny_slippers': 250,
  'roller_skates': 350,
  'axolotl_slippers': 350,
  'bee_slippers': 350,
  'duck_slippers': 300,
  'rocket_boots': 500,
  'wooden_clogs': 200,
  'cowboy_boots': 350,
  'dino_feet': 350,
  'frost_boots': 450,
  'cloud_hoppers': 500,
  // Gloves
  'boxing_gloves': 200,
  'mittens': 150,
  'crystal_gauntlets': 450,
  'claws': 400,
  'fingerless_gloves': 150,
  'star_bracers': 400,
  // Capes
  'aurora_cape': 500,
  'starry_cape': 450,
  'moon_cape': 500,
  'royal_cape': 450,
  'tattered_cape': 350,
  'flame_cape': 550,
  'waterfall_cape': 650,
  // Backs
  'greatsword': 400,
  'twin_katanas': 400,
  'backpack': 250,
  'guitar': 350,
  'jetpack': 600,
  'shield': 400,
  'quiver': 300,
  'snail_shell': 400,
  'umbrella': 250,
  // Wings
  'angel_wings': 800,
  'dragon_wings': 900,
  'butterfly_wings': 700,
  'crystal_wings': 900,
  'mechanical_wings': 950,
  'bat_wings': 750,
  'canopy_wings': 700,
  'stained_glass_wings': 850,
  // Tails
  'cat_tail': 300,
  'fox_tail': 350,
  'dragon_tail': 450,
  'demon_tail': 400,
  'bunny_tail': 250,
  'squirrel_tail': 400,
  // Shoulders
  'owl': 500,
  'jelly': 400,
  'pauldrons': 350,
  'parrot': 500,
  'little_frog': 450,
  // Pets
  'ghost': 700,
  'drone': 800,
  'little_cloud': 700,
  'baby_dragon': 1000,
  'lantern': 650,
  'mini_planet': 850,
  'little_ufo': 850,
  'moon_jellyfish': 800,
  // Auras
  'orbiting_stars': 700,
  'energy_rings': 800,
  'fireflies': 700,
  'petals': 700,
  'snowflakes': 700,
  'orbiting_hearts': 750,
  'bubbles': 700,
  'music_notes': 750,
  // Emotes
  'wave': 50,
  'clap': 50,
  'cheer': 75,
  'bow': 75,
  'salute': 75,
  'shrug': 75,
  'facepalm': 100,
  'point': 50,
  'think': 75,
  'laugh': 100,
  'dab': 200,
  'headbang': 150,
  'groove': 250,
  'robot': 250,
  'twirl': 150,
  'jumping_jacks': 100,
  'kick_dance': 350,
  'backflip': 400,
  'zombie': 200,
  'sit': 100,
};
