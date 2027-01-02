package cc.lumaapp.client.menu;

import cc.lumaapp.client.data.LauncherStats;
import cc.lumaapp.client.data.WorldStats;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CompletableFuture;
import java.util.function.Function;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.core.registries.BuiltInRegistries;
import net.minecraft.resources.Identifier;
import net.minecraft.world.level.block.Block;
import org.jspecify.annotations.Nullable;

/** What the Stats tab shows below its two tabs: playtime, the figures of the worlds and what was done most. */
final class StatsPanel {
	private static final String CUSTOM = "minecraft:custom";
	private static final String DISTANCE = "_one_cm";
	private static final int COLUMNS = 3;
	private static final int MOST = 5;
	private static final float CELL = 76;
	private static final float ROW = 36;
	private static final float HEADING = 44;
	private static final float SECTION_GAP = 14;
	private static final int CARD = 0x14FFFFFF;
	private static final int LINE = 0x14ECEAF4;

	private record Figure(String id, Function<WorldStats, String> value) {
	}

	private static final List<Figure> FIGURES = List.of(
		new Figure("world_time", s -> LumaTitleScreen.duration(s.ticks() / 20)),
		new Figure("distance", s -> LumaTitleScreen.distance(s.centimetres())),
		new Figure("mined", s -> LumaTitleScreen.number(s.mined())),
		new Figure("kills", s -> LumaTitleScreen.number(s.kills())),
		new Figure("deaths", s -> LumaTitleScreen.number(s.deaths())),
		new Figure("crafted", s -> LumaTitleScreen.number(s.crafted())),
		new Figure("damage_dealt", s -> damage(s, "damage_dealt")),
		new Figure("damage_taken", s -> damage(s, "damage_taken")),
		new Figure("jumps", s -> LumaTitleScreen.number(s.jumps())),
		new Figure("bred", s -> LumaTitleScreen.number(s.bred())),
		new Figure("fish", s -> LumaTitleScreen.number(s.fish())),
		new Figure("trades", s -> custom(s, "traded_with_villager")),
		new Figure("slept", s -> custom(s, "sleep_in_bed")),
		new Figure("chests", s -> custom(s, "open_chest")),
		new Figure("enchanted", s -> custom(s, "enchant_item")));

	private record Entry(String id, String name, long count) {
	}

	/** What was done most, worked out once for each set of statistics. */
	private record Most(
		WorldStats of, List<Entry> mined, List<Entry> travel, List<Entry> kills, List<Entry> killedBy, List<Entry> used,
		List<Entry> crafted
	) {
	}

	private final Ui ui;
	private final Scroller scroller = new Scroller("stats");
	private @Nullable Most most;
	private float content;

	StatsPanel(Ui ui) {
		this.ui = ui;
	}

	private static String t(String key) {
		return I18n.get("luma_client.stats." + key);
	}

	void scroll(float by) {
		scroller.by(by);
	}

	void top() {
		scroller.top();
	}

	void draw(
		Canvas c, float x, float y, float w, float h, long played, long launches,
		@Nullable CompletableFuture<LauncherStats> loading, boolean byMode
	) {
		float at = scroller.draw(ui, x + w + 11, y, h, content);
		ui.clip(x, y, w, h, () -> {
			float top = y - at;
			float line = playtime(c, x, top, w, played, launches) + SECTION_GAP;
			if (loading == null || loading.isCompletedExceptionally() || !loading.isDone()) {
				boolean failed = loading == null || loading.isCompletedExceptionally();
				c.text(Face.REGULAR, 16, failed ? t("nothing") : I18n.get("luma_client.play.loading"), x + 4, line + 22, Palette.TEXT_SECONDARY);
				content = line + HEADING - top;
				return;
			}
			LauncherStats stats = loading.join();
			line = byMode ? gameModes(c, stats, x, line, w) : figures(c, stats.total(), x, line, w);
			content = favourites(c, most(stats.total()), x, line, w) - top;
		});
	}

	private static float playtime(Canvas c, float x, float y, float w, long played, long launches) {
		float h = 112;
		c.rounded(x, y, w, h, 15, 0x38B49DF5, CARD);
		float side = 190;
		c.text(Face.REGULAR, 15, c.fit(Face.REGULAR, 15, t("instance_time"), w - side - 44), x + 22, y + 32, Palette.TEXT_SECONDARY);
		c.text(Face.BOLD, 42, c.fit(Face.BOLD, 42, LumaTitleScreen.duration(played), w - side - 44), x + 22, y + 72, Palette.TEXT);
		float right = x + w - side;
		c.fill(right - 14, y + 20, 1, h - 40, 0x26ECEAF4);
		pair(c, t("launches"), LumaTitleScreen.number(launches), right + 4, y + 30, side - 20);
		pair(c, t("average"), LumaTitleScreen.duration(played / launches), right + 4, y + 75, side - 20);
		return y + h;
	}

	private static void pair(Canvas c, String label, String value, float x, float y, float w) {
		c.text(Face.REGULAR, 14, c.fit(Face.REGULAR, 14, label, w), x, y - 4, Palette.TEXT_SECONDARY);
		c.text(Face.MEDIUM, 18, c.fit(Face.MEDIUM, 18, value, w), x, y + 16, Palette.TEXT);
	}

	private static float heading(Canvas c, String title, float x, float y, float w) {
		c.text(Face.MEDIUM, 18, c.fit(Face.MEDIUM, 18, title, w - 4), x + 4, y + 22, Palette.TEXT);
		return y + HEADING;
	}

	private static float figures(Canvas c, WorldStats stats, float x, float y, float w) {
		String worlds = t("worlds") + "  " + LumaTitleScreen.number(stats.worlds());
		c.right(Face.REGULAR, 15, worlds, x + w - 4, y + 22, Palette.TEXT_SECONDARY);
		float top = heading(c, t("worlds_title"), x, y, w - c.textWidth(Face.REGULAR, 15, worlds) - 20);
		int rows = (FIGURES.size() + COLUMNS - 1) / COLUMNS;
		float column = w / COLUMNS;
		c.rounded(x, top, w, rows * CELL, 15, CARD);
		for (int row = 1; row < rows; row++) {
			c.fill(x + 18, top + row * CELL, w - 36, 1, LINE);
		}
		for (int i = 0; i < FIGURES.size(); i++) {
			Figure figure = FIGURES.get(i);
			float left = x + i % COLUMNS * column + 18;
			float cell = top + i / COLUMNS * CELL;
			c.text(Face.BOLD, 22, c.fit(Face.BOLD, 22, figure.value.apply(stats), column - 24), left, cell + 29, Palette.TEXT);
			c.text(Face.REGULAR, 14, c.fit(Face.REGULAR, 14, t(figure.id), column - 24), left, cell + 54, Palette.TEXT_SECONDARY);
		}
		return top + rows * CELL + SECTION_GAP;
	}

	/** The same figures, survival and creative beside each other. */
	private static float gameModes(Canvas c, LauncherStats stats, float x, float y, float w) {
		float column = 118;
		float names = w - 3 * column - 20;
		float right = x + w - 14;
		WorldStats[] columns = {stats.survival(), stats.creative(), stats.total()};
		String[] titles = {t("survival"), t("creative"), t("total")};
		for (int i = 0; i < 3; i++) {
			c.right(Face.MEDIUM, 15, c.fit(Face.MEDIUM, 15, titles[i], column - 12), right - (2 - i) * column, y + 22,
				i == 2 ? Palette.TEXT_SECONDARY : Palette.ACCENT);
		}
		float top = heading(c, t("worlds_title"), x, y, names);
		c.rounded(x, top, w, (FIGURES.size() + 1) * ROW, 15, CARD);
		for (int r = 0; r <= FIGURES.size(); r++) {
			float middle = top + r * ROW + ROW / 2;
			if (r > 0) {
				c.fill(x + 14, top + r * ROW, w - 28, 1, LINE);
			}
			Figure figure = r == 0 ? null : FIGURES.get(r - 1);
			String label = t(figure == null ? "worlds" : figure.id);
			c.text(Face.REGULAR, 15, c.fit(Face.REGULAR, 15, label, names), x + 14, middle, Palette.TEXT_SECONDARY);
			for (int i = 0; i < 3; i++) {
				String value = figure == null ? LumaTitleScreen.number(columns[i].worlds()) : figure.value.apply(columns[i]);
				c.right(Face.MEDIUM, 16, c.fit(Face.MEDIUM, 16, value, column - 8), right - (2 - i) * column, middle,
					i == 2 ? Palette.TEXT_SECONDARY : Palette.TEXT);
			}
		}
		float bottom = top + (FIGURES.size() + 1) * ROW;
		c.text(Face.REGULAR, 14, c.fit(Face.REGULAR, 14, t("mode_hint"), w - 8), x + 4, bottom + 20, Palette.TEXT_MUTED);
		return bottom + 32 + SECTION_GAP;
	}

	private static float favourites(Canvas c, Most most, float x, float y, float w) {
		float line = y;
		if (!most.mined.isEmpty()) {
			line = blocks(c, most.mined, x, heading(c, t("top_mined"), x, line, w), w) + SECTION_GAP;
		}
		if (!most.travel.isEmpty()) {
			line = bars(c, most.travel, LumaTitleScreen::distance, x, heading(c, t("travel"), x, line, w), w) + SECTION_GAP;
		}
		line = beside(c, t("top_kills"), most.kills, t("killed_by"), most.killedBy, x, line, w);
		return beside(c, t("top_used"), most.used, t("top_crafted"), most.crafted, x, line, w);
	}

	private static float blocks(Canvas c, List<Entry> blocks, float x, float y, float w) {
		float h = 142;
		float column = w / MOST;
		c.rounded(x, y, w, h, 15, CARD);
		for (int i = 0; i < blocks.size(); i++) {
			Entry entry = blocks.get(i);
			float middle = x + (i + 0.5F) * column;
			Identifier id = Identifier.tryParse(entry.id);
			Block block = id == null ? null : BuiltInRegistries.BLOCK.getOptional(id).orElse(null);
			if (block != null) {
				c.block(block.defaultBlockState(), middle, y + 48, 60);
			} else {
				c.icon(Icon.BUILD, middle, y + 48, 34, Palette.TEXT_MUTED);
			}
			c.centered(Face.BOLD, 17, c.fit(Face.BOLD, 17, LumaTitleScreen.number(entry.count), column - 10), middle, y + 98, Palette.TEXT);
			c.centered(Face.REGULAR, 14, c.fit(Face.REGULAR, 14, entry.name, column - 10), middle, y + 120, Palette.TEXT_SECONDARY);
		}
		return y + h;
	}

	/** Two lists next to each other, or one over the whole width when the other has nothing in it. */
	private static float beside(
		Canvas c, String leftTitle, List<Entry> left, String rightTitle, List<Entry> right, float x, float y, float w
	) {
		if (left.isEmpty() && right.isEmpty()) {
			return y;
		}
		float half = left.isEmpty() || right.isEmpty() ? w : (w - 14) / 2;
		float bottom = y;
		if (!left.isEmpty()) {
			bottom = bars(c, left, LumaTitleScreen::number, x, heading(c, leftTitle, x, y, half), half);
		}
		if (!right.isEmpty()) {
			float from = x + w - half;
			bottom = Math.max(bottom, bars(c, right, LumaTitleScreen::number, from, heading(c, rightTitle, from, y, half), half));
		}
		return bottom + SECTION_GAP;
	}

	private static float bars(Canvas c, List<Entry> entries, Function<Long, String> format, float x, float y, float w) {
		float row = 42;
		float h = entries.size() * row + 16;
		c.rounded(x, y, w, h, 15, CARD);
		float length = w - 36;
		for (int i = 0; i < entries.size(); i++) {
			Entry entry = entries.get(i);
			float line = y + 8 + i * row;
			String value = format.apply(entry.count);
			float room = length - c.textWidth(Face.MEDIUM, 15, value) - 12;
			c.text(Face.REGULAR, 15, c.fit(Face.REGULAR, 15, entry.name, room), x + 18, line + 16, Palette.TEXT_SECONDARY);
			c.right(Face.MEDIUM, 15, value, x + w - 18, line + 16, Palette.TEXT);
			c.rounded(x + 18, line + 31, length, 4, 2, 0x1AFFFFFF);
			c.rounded(x + 18, line + 31, Math.max(4, length * entry.count / entries.getFirst().count), 4, 2, Palette.ACCENT);
		}
		return y + h;
	}

	private Most most(WorldStats stats) {
		if (most == null || most.of != stats) {
			most = new Most(
				stats, most(stats.of("minecraft:mined"), "block."),
				most(stats.of(CUSTOM).entrySet().stream()
					.filter(entry -> entry.getKey().endsWith(DISTANCE) && !entry.getKey().equals("minecraft:fall_one_cm"))
					.collect(java.util.stream.Collectors.toMap(Map.Entry::getKey, Map.Entry::getValue)), "stat."),
				most(stats.of("minecraft:killed"), "entity."), most(stats.of("minecraft:killed_by"), "entity."),
				most(stats.of("minecraft:used"), "item.", "block."), most(stats.of("minecraft:crafted"), "item.", "block."));
		}
		return most;
	}

	private static List<Entry> most(Map<String, Long> counts, String... kinds) {
		return counts.entrySet().stream()
			.filter(entry -> entry.getValue() > 0)
			.sorted(Map.Entry.<String, Long>comparingByValue(Comparator.reverseOrder()).thenComparing(Map.Entry.comparingByKey()))
			.limit(MOST)
			.map(entry -> new Entry(entry.getKey(), StatsScreen.name(entry.getKey(), kinds), entry.getValue()))
			.toList();
	}

	private static String custom(WorldStats stats, String name) {
		return LumaTitleScreen.number(stats.of(CUSTOM).getOrDefault("minecraft:" + name, 0L));
	}

	/** Kept in tenths of a health point. */
	private static String damage(WorldStats stats, String name) {
		return LumaTitleScreen.number(Math.round(stats.of(CUSTOM).getOrDefault("minecraft:" + name, 0L) / 10.0));
	}
}
