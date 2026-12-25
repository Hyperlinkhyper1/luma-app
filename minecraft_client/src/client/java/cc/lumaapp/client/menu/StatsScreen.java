package cc.lumaapp.client.menu;

import cc.lumaapp.client.data.LauncherStats;
import cc.lumaapp.client.data.WorldStats;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.concurrent.CompletableFuture;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.core.registries.BuiltInRegistries;
import net.minecraft.locale.Language;
import net.minecraft.network.chat.Component;
import org.jspecify.annotations.Nullable;

/** Every statistic Minecraft keeps, one kind at a time, with survival and creative beside each other. */
public final class StatsScreen extends PanelScreen {
	private static final float SIDEBAR = 290;
	private static final float COLUMN = 126;
	private static final float ROW = 42;
	private static final float TOP = 96;
	private static final float FOOTER = 78;
	private static final String CUSTOM = "minecraft:custom";
	private static final String DISTANCE = "_one_cm";
	private static final Set<String> TIMES = Set.of(
		"minecraft:play_time", "minecraft:total_world_time", "minecraft:time_since_death",
		"minecraft:time_since_rest", "minecraft:sneak_time");

	private enum Section {
		GENERAL("general", CUSTOM, Icon.STATS),
		DISTANCES("distance", CUSTOM, Icon.HIKING),
		MINED("mined", "minecraft:mined", Icon.BUILD),
		CRAFTED("crafted", "minecraft:crafted", Icon.WIDGETS),
		USED("used", "minecraft:used", Icon.MOUSE),
		BROKEN("broken", "minecraft:broken", Icon.WARNING),
		PICKED_UP("picked_up", "minecraft:picked_up", Icon.ADD),
		DROPPED("dropped", "minecraft:dropped", Icon.REMOVE),
		KILLS("kills", "minecraft:killed", Icon.GAMEPAD),
		KILLED_BY("killed_by", "minecraft:killed_by", Icon.HEART);

		final String id;
		final String kind;
		final Icon icon;

		Section(String id, String kind, Icon icon) {
			this.id = id;
			this.kind = kind;
			this.icon = icon;
		}
	}

	private record Row(String name, String survival, String creative, String total, long count) {
	}

	/** What the rows were made for, so that they are only made again when that changes. */
	private record Shown(Section section, String query, LauncherStats stats) {
	}

	private final @Nullable CompletableFuture<LauncherStats> instance;
	private final @Nullable CompletableFuture<LauncherStats> everything;
	private final Scroller scroll = new Scroller("stats");
	private boolean all;
	private Section section = Section.GENERAL;
	private @Nullable Shown shown;
	private List<Row> rows = List.of();

	StatsScreen(
		@Nullable Screen parent, @Nullable CompletableFuture<LauncherStats> instance,
		@Nullable CompletableFuture<LauncherStats> everything, boolean all
	) {
		super(Component.translatable("luma_client.tab.stats"), parent, SettingRow.own("stats.search"));
		this.instance = instance;
		this.everything = everything;
		this.all = all;
	}

	private static String t(String key) {
		return I18n.get("luma_client." + key);
	}

	@Override
	protected void content(Canvas c, float x, float y, float w, float h) {
		CompletableFuture<LauncherStats> loading = all ? everything : instance;
		boolean failed = loading == null || loading.isCompletedExceptionally();
		LauncherStats stats = !failed && loading.isDone() ? loading.join() : null;

		c.text(Face.BOLD, 25, title.getString(), x + 28, y + 48, Palette.TEXT);
		float searchWidth = Math.min(300, w * 0.3F);
		search.draw(ui, x + w - 28 - searchWidth, y + 26, searchWidth, 44);
		if (everything != null) {
			ui.choice("stats scope", title.getString(), t(all ? "stats.all_instances" : "stats.this_instance"),
				x + w - 42 - searchWidth - 290, y + 48, 290, step -> {
					all = !all;
					scroll.top();
				});
		}

		float room = h - TOP - FOOTER;
		sidebar(c, stats, x + 20, y + TOP, SIDEBAR - 28, room);
		if (stats != null) {
			table(c, stats, x + SIDEBAR + 12, y + TOP, w - SIDEBAR - 40, room);
		} else {
			c.centered(Face.REGULAR, 16, t(failed ? "stats.nothing" : "play.loading"),
				x + SIDEBAR + (w - SIDEBAR) / 2, y + TOP + room / 2, Palette.TEXT_SECONDARY);
		}

		c.fill(x + 1, y + h - FOOTER + 8, w - 2, 1, 0x1AECEAF4);
		c.text(Face.REGULAR, 14, c.fit(Face.REGULAR, 14, t("stats.mode_hint"), w - 320), x + 28, y + h - 35, Palette.TEXT_MUTED);
		ui.button("done", I18n.get("gui.done"), x + w - 28 - 240, y + h - 57, 240, 44, true, this::onClose);
	}

	@Override
	protected void scrolled(float amount) {
		scroll.by(amount);
	}

	private void sidebar(Canvas c, @Nullable LauncherStats stats, float x, float y, float w, float room) {
		float step = Math.min(50, room / Section.values().length);
		for (Section each : Section.values()) {
			float h = step - 4;
			float middle = y + h / 2;
			String label = t("stats." + each.id);
			float hover = ui.area("section " + each.id, label, x, y, w, h, () -> {
				section = each;
				scroll.top();
			});
			float on = ui.ease("section on " + each.id, section == each ? 1 : 0, 18);
			c.rounded(x, y, w, h, 11, Palette.mix(Palette.fade(0x18FFFFFF, hover), Palette.ACCENT_SUBTLE, on));
			c.icon(each.icon, x + 22, middle, 20, Palette.mix(Palette.TEXT_MUTED, Palette.ACCENT, on));
			String sum = stats == null ? "" : sum(each, stats.total());
			float sumWidth = c.textWidth(Face.REGULAR, 14, sum);
			c.text(Face.MEDIUM, 16, c.fit(Face.MEDIUM, 16, label, w - 62 - sumWidth), x + 42, middle,
				Palette.mix(Palette.TEXT_SECONDARY, Palette.TEXT, Math.max(on, hover)));
			c.right(Face.REGULAR, 14, sum, x + w - 12, middle, Palette.TEXT_MUTED);
			y += step;
		}
	}

	/** The statistics under General have nothing in common to add up. */
	private static String sum(Section section, WorldStats stats) {
		return switch (section) {
			case GENERAL -> "";
			case DISTANCES -> LumaTitleScreen.distance(stats.centimetres());
			default -> LumaTitleScreen.number(stats.of(section.kind).values().stream().mapToLong(Long::longValue).sum());
		};
	}

	private void table(Canvas c, LauncherStats stats, float x, float y, float w, float room) {
		Shown now = new Shown(section, search.query(), stats);
		if (shown == null || shown.stats != stats || shown.section != section || !shown.query.equals(now.query)) {
			if (shown != null && !shown.query.equals(now.query)) {
				scroll.top();
			}
			shown = now;
			rows = rows(now);
		}
		float right = x + w - 14;
		float names = w - 3 * COLUMN - 34;
		String[] titles = {t("stats.survival"), t("stats.creative"), t("stats.total")};
		c.text(Face.MEDIUM, 17, c.fit(Face.MEDIUM, 17, t("stats." + section.id), names), x + 12, y + 14, Palette.TEXT);
		for (int i = 0; i < 3; i++) {
			c.right(Face.MEDIUM, 15, c.fit(Face.MEDIUM, 15, titles[i], COLUMN - 12), right - (2 - i) * COLUMN, y + 14,
				i == 2 ? Palette.TEXT_SECONDARY : Palette.ACCENT);
		}
		float top = y + 36;
		float height = room - 36;
		float at = scroll.draw(ui, x + w + 10, top, height, rows.size() * ROW);
		ui.clip(x, top, w, height, () -> {
			for (int i = Math.max(0, (int) (at / ROW)); i < rows.size() && i * ROW - at < height; i++) {
				Row row = rows.get(i);
				float line = top + i * ROW - at;
				float middle = line + ROW / 2;
				if (i % 2 == 0) {
					c.rounded(x, line, w, ROW, 10, 0x12FFFFFF);
				}
				c.text(Face.REGULAR, 15, c.fit(Face.REGULAR, 15, row.name, names), x + 12, middle, Palette.TEXT);
				value(c, row.survival, right - 2 * COLUMN, middle, Palette.TEXT);
				value(c, row.creative, right - COLUMN, middle, Palette.TEXT);
				value(c, row.total, right, middle, Palette.TEXT_SECONDARY);
			}
		});
		if (rows.isEmpty()) {
			c.icon(section.icon, x + w / 2, top + height / 2 - 30, 44, Palette.TEXT_MUTED);
			c.centered(Face.REGULAR, 16, t(search.isEmpty() ? "stats.nothing" : "options.nothing"),
				x + w / 2, top + height / 2 + 16, Palette.TEXT_SECONDARY);
		}
	}

	private static void value(Canvas c, String value, float right, float middle, int color) {
		c.right(Face.MEDIUM, 16, c.fit(Face.MEDIUM, 16, value, COLUMN - 8), right, middle, color);
	}

	private static List<Row> rows(Shown of) {
		Section section = of.section;
		LauncherStats stats = of.stats;
		Set<String> ids = new HashSet<>(stats.total().of(section.kind).keySet());
		if (section.kind.equals(CUSTOM)) {
			// Minecraft only writes down what happened, but these are few enough to show all of.
			BuiltInRegistries.CUSTOM_STAT.forEach(id -> ids.add(id.toString()));
			ids.removeIf(id -> id.endsWith(DISTANCE) != (section == Section.DISTANCES));
		}
		List<Row> rows = new ArrayList<>();
		for (String id : ids) {
			String name = name(section, id);
			if (name.toLowerCase(Locale.ROOT).contains(of.query)) {
				long total = count(stats.total(), section, id);
				rows.add(new Row(name, format(section, id, count(stats.survival(), section, id)),
					format(section, id, count(stats.creative(), section, id)), format(section, id, total), total));
			}
		}
		Comparator<Row> byName = Comparator.comparing(Row::name, String.CASE_INSENSITIVE_ORDER);
		rows.sort(section == Section.GENERAL ? byName : Comparator.comparingLong(Row::count).reversed().thenComparing(byName));
		return rows;
	}

	private static long count(WorldStats stats, Section section, String id) {
		return stats.of(section.kind).getOrDefault(id, 0L);
	}

	private static String format(Section section, String id, long value) {
		if (section == Section.DISTANCES) {
			return LumaTitleScreen.distance(value);
		}
		if (section == Section.GENERAL && TIMES.contains(id)) {
			return LumaTitleScreen.duration(value / 20);
		}
		if (section == Section.GENERAL && id.startsWith("minecraft:damage_")) {
			// Kept in tenths of a health point.
			return LumaTitleScreen.number(Math.round(value / 10.0));
		}
		return LumaTitleScreen.number(value);
	}

	/** The game's own name for it, or one made from the id when the mod it came from is gone. */
	private static String name(Section section, String id) {
		String key = id.replace(':', '.').replace('/', '.');
		String[] kinds = switch (section) {
			case GENERAL, DISTANCES -> new String[] {"stat."};
			case MINED -> new String[] {"block."};
			case KILLS, KILLED_BY -> new String[] {"entity."};
			default -> new String[] {"item.", "block."};
		};
		for (String kind : kinds) {
			if (Language.getInstance().has(kind + key)) {
				return I18n.get(kind + key);
			}
		}
		String words = id.substring(id.indexOf(':') + 1).replace('_', ' ').replace('/', ' ');
		return words.isEmpty() ? id : Character.toUpperCase(words.charAt(0)) + words.substring(1);
	}
}
