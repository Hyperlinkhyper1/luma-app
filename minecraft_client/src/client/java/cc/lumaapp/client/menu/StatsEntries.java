package cc.lumaapp.client.menu;

import cc.lumaapp.client.data.WorldStats;
import java.util.ArrayList;
import java.util.Collection;
import java.util.Comparator;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.function.UnaryOperator;
import net.fabricmc.loader.api.FabricLoader;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.core.registries.BuiltInRegistries;
import net.minecraft.resources.Identifier;
import net.minecraft.world.entity.EntityType;
import net.minecraft.world.entity.MobCategory;
import net.minecraft.world.item.BlockItem;
import net.minecraft.world.item.Item;
import net.minecraft.world.item.Items;
import org.jspecify.annotations.Nullable;

/** What the stats screen lists: every statistic, item or mob, grouped and in order. */
final class StatsEntries {
	private static final String CUSTOM = "minecraft:custom";
	private static final String DISTANCE = "_one_cm";
	private static final Set<String> TIMES = Set.of(
		"minecraft:play_time", "minecraft:total_world_time", "minecraft:time_since_death",
		"minecraft:time_since_rest", "minecraft:sneak_time");

	/** One thing that is counted, such as how often an item was used. */
	record Measure(String kind, String label) {
	}

	enum Group {
		KIND, MOD, NONE;

		String label() {
			return t("group." + name().toLowerCase(Locale.ROOT));
		}
	}

	/** {@code counts} has a row for each measure: survival, creative and total, or the total alone. */
	record Entry(String id, String name, String kind, long[][] counts) {
		long total(int measure) {
			return counts[measure][counts[measure].length - 1];
		}

		boolean isEmpty() {
			for (int i = 0; i < counts.length; i++) {
				if (total(i) != 0) {
					return false;
				}
			}
			return true;
		}
	}

	record Section(String title, List<Entry> entries) {
	}

	private static final List<Measure> GENERAL = List.of(new Measure(CUSTOM, ""));

	private StatsEntries() {
	}

	private static String t(String key) {
		return I18n.get("luma_client.stats." + key);
	}

	static List<Measure> general() {
		return GENERAL;
	}

	static List<Measure> items() {
		List<Measure> measures = new ArrayList<>();
		for (String kind : List.of("mined", "crafted", "used", "broken", "picked_up", "dropped")) {
			measures.add(new Measure("minecraft:" + kind, I18n.get("stat_type.minecraft." + kind)));
		}
		return measures;
	}

	static List<Measure> mobs() {
		return List.of(new Measure("minecraft:killed", t("kills")), new Measure("minecraft:killed_by", t("killed_by")));
	}

	/** {@code columns} is survival, creative and total, or one world or server. A {@code sort} below 0 is by name. */
	static List<Section> of(List<Measure> measures, List<WorldStats> columns, String query, Group group, int sort, boolean empty) {
		boolean general = measures == GENERAL;
		boolean items = measures.size() > 2;
		Map<String, long[][]> counts = new HashMap<>();
		for (int m = 0; m < measures.size(); m++) {
			String kind = measures.get(m).kind;
			UnaryOperator<String> same = kind.equals("minecraft:mined") ? StatsEntries::itemOf : id -> id;
			for (int column = 0; column < columns.size(); column++) {
				int of = column;
				int measure = m;
				columns.get(column).of(kind).forEach((id, count) ->
					counts.computeIfAbsent(same.apply(id), key -> new long[measures.size()][columns.size()])[measure][of] += count);
			}
		}
		if (empty) {
			for (String id : everything(general, items)) {
				counts.computeIfAbsent(id, key -> new long[measures.size()][columns.size()]);
			}
		}
		List<Entry> entries = new ArrayList<>();
		counts.forEach((id, values) -> {
			String name = general ? StatsScreen.name(id, "stat.")
				: items ? StatsScreen.name(id, "item.", "block.") : StatsScreen.name(id, "entity.");
			Entry entry = new Entry(id, name, kind(id, general, items), values);
			if ((empty || !entry.isEmpty()) && (name.toLowerCase(Locale.ROOT).contains(query) || id.contains(query))) {
				entries.add(entry);
			}
		});
		Comparator<Entry> byName = Comparator.comparing(Entry::name, String.CASE_INSENSITIVE_ORDER).thenComparing(Entry::id);
		entries.sort(sort < 0 ? byName : Comparator.comparingLong((Entry entry) -> entry.total(sort)).reversed().thenComparing(byName));
		return grouped(entries, group, general, items);
	}

	private static List<Section> grouped(List<Entry> entries, Group group, boolean general, boolean items) {
		Map<String, List<Entry>> groups = new LinkedHashMap<>();
		if (group == Group.KIND) {
			for (String kind : general ? List.of("general", "distance", "time") : items ? List.of("blocks", "items") : List.of("hostile", "creatures")) {
				groups.put(t(kind), new ArrayList<>());
			}
		}
		Map<String, String> mods = new HashMap<>();
		for (Entry entry : entries) {
			String title = switch (group) {
				case KIND -> t(entry.kind);
				case MOD -> mods.computeIfAbsent(entry.id.substring(0, Math.max(0, entry.id.indexOf(':'))), StatsEntries::mod);
				case NONE -> "";
			};
			groups.computeIfAbsent(title, key -> new ArrayList<>()).add(entry);
		}
		List<Section> sections = new ArrayList<>();
		groups.forEach((title, of) -> {
			if (!of.isEmpty()) {
				sections.add(new Section(title, of));
			}
		});
		return sections;
	}

	private static String mod(String namespace) {
		return FabricLoader.getInstance().getModContainer(namespace).map(mod -> mod.getMetadata().getName()).orElse(namespace);
	}

	private static Collection<String> everything(boolean general, boolean items) {
		List<String> ids = new ArrayList<>();
		if (general) {
			BuiltInRegistries.CUSTOM_STAT.forEach(id -> ids.add(id.toString()));
		} else if (items) {
			for (Item item : BuiltInRegistries.ITEM) {
				if (item != Items.AIR) {
					ids.add(BuiltInRegistries.ITEM.getKey(item).toString());
				}
			}
		} else {
			for (EntityType<?> type : BuiltInRegistries.ENTITY_TYPE) {
				Identifier id = BuiltInRegistries.ENTITY_TYPE.getKey(type);
				if (type.getCategory() != MobCategory.MISC || BuiltInRegistries.ITEM.containsKey(id.withSuffix("_spawn_egg"))) {
					ids.add(id.toString());
				}
			}
		}
		return ids;
	}

	/** A block that was mined counts with the item it is in the inventory, as a wall torch does with the torch. */
	private static String itemOf(String block) {
		Identifier id = Identifier.tryParse(block);
		Item item = id == null ? Items.AIR : BuiltInRegistries.BLOCK.getOptional(id).map(of -> of.asItem()).orElse(Items.AIR);
		return item == Items.AIR ? block : BuiltInRegistries.ITEM.getKey(item).toString();
	}

	static @Nullable Item item(String id) {
		Identifier name = Identifier.tryParse(id);
		Item item = name == null ? null : BuiltInRegistries.ITEM.getOptional(name).orElse(null);
		return item == Items.AIR ? null : item;
	}

	static @Nullable EntityType<?> mob(String id) {
		Identifier name = Identifier.tryParse(id);
		return name == null ? null : BuiltInRegistries.ENTITY_TYPE.getOptional(name).orElse(null);
	}

	private static String kind(String id, boolean general, boolean items) {
		if (general) {
			return id.endsWith(DISTANCE) ? "distance" : TIMES.contains(id) ? "time" : "general";
		}
		if (items) {
			Item item = item(id);
			return item == null ? (Identifier.tryParse(id) instanceof Identifier name && BuiltInRegistries.BLOCK.containsKey(name) ? "blocks" : "items")
				: item instanceof BlockItem ? "blocks" : "items";
		}
		EntityType<?> type = mob(id);
		return type != null && type.getCategory() == MobCategory.MONSTER ? "hostile" : "creatures";
	}

	static String format(String id, long value) {
		if (id.endsWith(DISTANCE)) {
			return LumaTitleScreen.distance(value);
		}
		if (TIMES.contains(id)) {
			return LumaTitleScreen.duration(value / 20);
		}
		// Kept in tenths of a health point.
		return LumaTitleScreen.number(id.startsWith("minecraft:damage_") ? Math.round(value / 10.0) : value);
	}
}
