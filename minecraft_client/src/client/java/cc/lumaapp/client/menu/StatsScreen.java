package cc.lumaapp.client.menu;

import cc.lumaapp.client.data.LauncherStats;
import cc.lumaapp.client.data.PlaceStats;
import cc.lumaapp.client.data.WorldStats;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import com.mojang.blaze3d.platform.InputConstants;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CompletableFuture;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.input.KeyEvent;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.core.Holder;
import net.minecraft.core.component.DataComponentMap;
import net.minecraft.core.component.DataComponents;
import net.minecraft.core.registries.BuiltInRegistries;
import net.minecraft.locale.Language;
import net.minecraft.network.chat.Component;
import net.minecraft.world.entity.EntityType;
import net.minecraft.world.item.Item;
import net.minecraft.world.item.ItemStack;
import org.jspecify.annotations.Nullable;

/**
 * Every statistic Minecraft keeps, of all instances, this one, or a single
 * world or server. Items and mobs are tiles that tell more when pointed at.
 */
public final class StatsScreen extends PanelScreen {
	private static final float SIDEBAR = 290;
	private static final float COLUMN = 126;
	private static final float ROW = 42;
	private static final float HEADING = 46;
	private static final float TOP = 96;
	private static final float FOOTER = 78;
	private static final float SCOPE = 340;
	private static final float SCOPE_ROW = 44;

	private enum Page {
		GENERAL("general", Icon.STATS, 0),
		ITEMS("items", Icon.WIDGETS, 78),
		MOBS("mobs", Icon.GAMEPAD, 128);

		final String id;
		final Icon icon;
		/** How large a tile is at least; 0 for a list. */
		final float tile;

		Page(String id, Icon icon, float tile) {
			this.id = id;
			this.icon = icon;
			this.tile = tile;
		}

		List<StatsEntries.Measure> measures() {
			return switch (this) {
				case GENERAL -> StatsEntries.general();
				case ITEMS -> StatsEntries.items();
				case MOBS -> StatsEntries.mobs();
			};
		}
	}

	/** What the arrows go through. {@code stats} is null while it is not known, or never will be. */
	private record Scope(String name, Icon icon, @Nullable List<WorldStats> stats, @Nullable String missing, boolean server) {
	}

	/** What the lines were made for, next to the stats themselves. */
	private record Shown(Page page, String query, StatsEntries.Group group, int sort, boolean empty, int columns) {
	}

	/** A heading, or the entries beside each other. */
	private record Line(@Nullable String heading, List<StatsEntries.Entry> entries, float top, float height) {
	}

	private final @Nullable CompletableFuture<LauncherStats> instance;
	private final @Nullable CompletableFuture<LauncherStats> everything;
	private final CompletableFuture<List<PlaceStats>> places = PlaceStats.load();
	private final Scroller scroll = new Scroller("stats");
	private final Scroller scopeScroll = new Scroller("scopes");
	private final Mobs mobs = new Mobs();
	private final Map<String, ItemStack> stacks = new HashMap<>();
	private final int[] sorts = {-1, 2, 0};
	private StatsEntries.Group group = StatsEntries.Group.KIND;
	private boolean empty;
	private int scope;
	private boolean choosing;
	private Page page = Page.GENERAL;
	private @Nullable Shown shown;
	private @Nullable List<WorldStats> shownStats;
	private List<Line> lines = List.of();
	private List<StatsEntries.Measure> measures = Page.GENERAL.measures();
	private StatsEntries.@Nullable Entry pointed;

	StatsScreen(
		@Nullable Screen parent, @Nullable CompletableFuture<LauncherStats> instance,
		@Nullable CompletableFuture<LauncherStats> everything, boolean all
	) {
		super(Component.translatable("luma_client.tab.stats"), parent, SettingRow.own("stats.search"));
		this.instance = instance;
		this.everything = everything;
		this.scope = all || everything == null ? 0 : 1;
	}

	private static String t(String key) {
		return I18n.get("luma_client." + key);
	}

	private List<Scope> scopes() {
		List<Scope> scopes = new ArrayList<>();
		if (everything != null) {
			scopes.add(together(t("stats.all_instances"), Icon.LAYERS, everything));
		}
		scopes.add(together(t("stats.this_instance"), Icon.HOME, instance));
		if (places.isDone() && !places.isCompletedExceptionally()) {
			for (PlaceStats place : places.join()) {
				boolean known = !place.stats().counts().isEmpty();
				scopes.add(new Scope(place.name(), place.server() ? Icon.SERVER : Icon.WORLD, known ? List.of(place.stats()) : null,
					known ? null : t(place.server() ? "stats.server_empty" : "stats.nothing"), place.server()));
			}
		}
		return scopes;
	}

	private static Scope together(String name, Icon icon, @Nullable CompletableFuture<LauncherStats> loading) {
		if (loading == null || loading.isCompletedExceptionally()) {
			return new Scope(name, icon, null, t("stats.nothing"), false);
		}
		if (!loading.isDone()) {
			return new Scope(name, icon, null, t("play.loading"), false);
		}
		LauncherStats stats = loading.join();
		return new Scope(name, icon, List.of(stats.survival(), stats.creative(), stats.total()), null, false);
	}

	private void choose(int index) {
		scope = index;
		choosing = false;
		scroll.top();
	}

	@Override
	protected void content(Canvas c, float x, float y, float w, float h) {
		List<Scope> scopes = scopes();
		scope = Math.min(scope, scopes.size() - 1);
		Scope now = scopes.get(scope);

		c.text(Face.BOLD, 25, title.getString(), x + 28, y + 48, Palette.TEXT);
		float searchWidth = Math.min(300, w * 0.3F);
		search.draw(ui, x + w - 28 - searchWidth, y + 26, searchWidth, 44);
		float scopeX = x + w - 42 - searchWidth - SCOPE;
		scope(c, scopes, now, scopeX, y + 29);

		float room = h - TOP - FOOTER;
		sidebar(c, x + 20, y + TOP, SIDEBAR - 28);
		pointed = null;
		float left = x + SIDEBAR + 12;
		float width = w - SIDEBAR - 40;
		if (now.stats != null) {
			float summary = summary(c, now.stats.getLast(), left, y + TOP + room, width);
			list(c, now.stats, left, y + TOP, width, room - summary - 12);
		} else {
			c.icon(now.icon, left + width / 2, y + TOP + room / 2 - 34, 44, Palette.TEXT_MUTED);
			c.centered(Face.REGULAR, 16, c.fit(Face.REGULAR, 16, String.valueOf(now.missing), width),
				left + width / 2, y + TOP + room / 2 + 12, Palette.TEXT_SECONDARY);
		}

		c.fill(x + 1, y + h - FOOTER + 8, w - 2, 1, 0x1AECEAF4);
		String hint = now.server ? t("stats.server_hint") : scope < (everything == null ? 1 : 2) ? t("stats.mode_hint") : "";
		c.text(Face.REGULAR, 14, c.fit(Face.REGULAR, 14, hint, w - 320), x + 28, y + h - 35, Palette.TEXT_MUTED);
		ui.button("done", I18n.get("gui.done"), x + w - 28 - 240, y + h - 57, 240, 44, true, this::onClose);
		if (choosing) {
			c.graphics.nextStratum();
			chooser(c, scopes, scopeX, y + 76, Math.min(scopes.size() * SCOPE_ROW, room - 20));
		} else if (pointed != null && !asking()) {
			c.graphics.nextStratum();
			details(c, pointed, now.stats.size());
		}
	}

	/** The arrows go to the one before and after; the name between them opens the whole list. */
	private void scope(Canvas c, List<Scope> scopes, Scope now, float x, float y) {
		float h = 38;
		int count = scopes.size();
		c.rounded(x, y, SCOPE, h, 10, 0x1FFFFFFF);
		float middle = ui.area("stats scope", now.name, x + 38, y, SCOPE - 76, h, () -> choosing = true,
			step -> choose(Math.floorMod(scope + step, count)));
		float back = ui.area("stats scope back", now.name, x, y, 38, h, () -> choose(Math.floorMod(scope - 1, count)));
		float next = ui.area("stats scope next", now.name, x + SCOPE - 38, y, 38, h, () -> choose((scope + 1) % count));
		c.rounded(x, y, 38, h, 10, Palette.fade(0x30FFFFFF, back));
		c.rounded(x + SCOPE - 38, y, 38, h, 10, Palette.fade(0x30FFFFFF, next));
		c.icon(Icon.CHEVRON_LEFT, x + 19, y + h / 2, 22, Palette.mix(Palette.TEXT_SECONDARY, Palette.TEXT, back));
		c.icon(Icon.CHEVRON, x + SCOPE - 19, y + h / 2, 22, Palette.mix(Palette.TEXT_SECONDARY, Palette.TEXT, next));
		String name = c.fit(Face.MEDIUM, 16, now.name, SCOPE - 150);
		float width = c.textWidth(Face.MEDIUM, 16, name);
		int color = Palette.mix(Palette.TEXT, Palette.ACCENT_HOVER, middle);
		float start = x + (SCOPE - width) / 2;
		c.icon(now.icon, start - 18, y + h / 2, 18, Palette.ACCENT);
		c.text(Face.MEDIUM, 16, name, start, y + h / 2, color);
		c.icon(Icon.DOWN, start + width + 16, y + h / 2, 18, Palette.mix(Palette.TEXT_MUTED, Palette.TEXT, middle));
	}

	private void chooser(Canvas c, List<Scope> scopes, float x, float y, float h) {
		ui.only();
		ui.area("close scopes", "", 0, 0, c.width, c.height, () -> choosing = false);
		c.rounded(x, y, SCOPE, h + 16, 14, Palette.SURFACE);
		c.outline(x, y, SCOPE, h + 16, 14, 1, Palette.BORDER);
		ui.area("scopes", "", x, y, SCOPE, h + 16, () -> { });
		float at = scopeScroll.draw(ui, x + SCOPE - 9, y + 8, h, scopes.size() * SCOPE_ROW);
		ui.clip(x, y + 8, SCOPE, h, () -> {
			for (int i = 0; i < scopes.size(); i++) {
				float line = y + 8 + i * SCOPE_ROW - at;
				if (line + SCOPE_ROW < y || line > y + h + 8) {
					continue;
				}
				int index = i;
				Scope each = scopes.get(i);
				float hover = ui.area("scope " + i, each.name, x + 8, line, SCOPE - 24, SCOPE_ROW - 2, () -> choose(index));
				c.rounded(x + 8, line, SCOPE - 24, SCOPE_ROW - 2, 9, i == scope ? Palette.ACCENT_SUBTLE : Palette.fade(0x18FFFFFF, hover));
				float middle = line + SCOPE_ROW / 2 - 1;
				c.icon(each.icon, x + 30, middle, 20, i == scope ? Palette.ACCENT : Palette.TEXT_MUTED);
				c.text(Face.MEDIUM, 16, c.fit(Face.MEDIUM, 16, each.name, SCOPE - 80), x + 50, middle,
					each.stats == null ? Palette.TEXT_MUTED : Palette.TEXT);
			}
		});
	}

	@Override
	protected void scrolled(float amount) {
		(choosing ? scopeScroll : scroll).by(amount);
	}

	@Override
	public boolean keyPressed(KeyEvent event) {
		if (choosing && event.key() == InputConstants.KEY_ESCAPE) {
			choosing = false;
			return true;
		}
		return super.keyPressed(event);
	}

	private void sidebar(Canvas c, float x, float y, float w) {
		for (Page each : Page.values()) {
			float h = 46;
			float middle = y + h / 2;
			String label = t("stats." + each.id);
			float hover = ui.area("section " + each.id, label, x, y, w, h, () -> {
				page = each;
				scroll.top();
			});
			float on = ui.ease("section on " + each.id, page == each ? 1 : 0, 18);
			c.rounded(x, y, w, h, 11, Palette.mix(Palette.fade(0x18FFFFFF, hover), Palette.ACCENT_SUBTLE, on));
			c.icon(each.icon, x + 22, middle, 20, Palette.mix(Palette.TEXT_MUTED, Palette.ACCENT, on));
			c.text(Face.MEDIUM, 16, c.fit(Face.MEDIUM, 16, label, w - 54), x + 42, middle,
				Palette.mix(Palette.TEXT_SECONDARY, Palette.TEXT, Math.max(on, hover)));
			y += h + 4;
		}
		y += 14;
		c.fill(x + 4, y, w - 8, 1, 0x1AECEAF4);
		y += 30;
		StatsEntries.Group[] groups = StatsEntries.Group.values();
		y = filter(c, "group", group.label(), x, y, w, step -> group = groups[Math.floorMod(group.ordinal() + step, groups.length)]);
		List<StatsEntries.Measure> by = page.measures();
		int sort = sorts[page.ordinal()];
		String order = sort < 0 ? t("stats.sort.name") : page == Page.GENERAL ? t("stats.total") : by.get(sort).label();
		y = filter(c, "sort", order, x, y, w, step ->
			sorts[page.ordinal()] = Math.floorMod(sort + 1 + step, by.size() + 1) - 1);
		float hover = ui.area("show empty", t("stats.show_empty"), x, y - 6, w, 46, () -> {
			empty = !empty;
			scroll.top();
		});
		c.rounded(x, y - 6, w, 46, 11, Palette.mix(0x12FFFFFF, 0x26FFFFFF, hover));
		c.text(Face.MEDIUM, 15, c.fit(Face.MEDIUM, 15, t("stats.show_empty"), w - 80), x + 14, y + 17, Palette.TEXT);
		ui.knob("show empty", x + w - 56, y + 17, empty);
	}

	private float filter(Canvas c, String id, String value, float x, float y, float w, java.util.function.IntConsumer step) {
		String label = t("stats." + id);
		c.text(Face.REGULAR, 14, c.fit(Face.REGULAR, 14, label, w - 8), x + 4, y, Palette.TEXT_MUTED);
		ui.choice("stats " + id, label, value, x, y + 34, w, by -> {
			step.accept(by);
			scroll.top();
		});
		return y + 82;
	}

	private record Figure(String label, String value) {
	}

	/** What everything adds up to, along the bottom. Returns how high it is. */
	private float summary(Canvas c, WorldStats stats, float x, float bottom, float w) {
		List<Figure> figures = new ArrayList<>();
		if (page == Page.GENERAL) {
			figures.add(new Figure(t("stats.instance_time"), LumaTitleScreen.duration(stats.ticks() / 20)));
			figures.add(new Figure(t("stats.distance"), LumaTitleScreen.distance(stats.centimetres())));
			figures.add(new Figure(t("stats.jumps"), LumaTitleScreen.number(stats.jumps())));
			figures.add(new Figure(t("stats.deaths"), LumaTitleScreen.number(stats.deaths())));
		} else {
			for (StatsEntries.Measure measure : page.measures()) {
				long sum = stats.of(measure.kind()).values().stream().mapToLong(Long::longValue).sum();
				figures.add(new Figure(measure.label(), LumaTitleScreen.number(sum)));
			}
		}
		float h = 66;
		float y = bottom - h;
		c.rounded(x, y, w, h, 12, 0x14FFFFFF);
		float column = (w - 16) / figures.size();
		for (int i = 0; i < figures.size(); i++) {
			float left = x + 16 + i * column;
			c.text(Face.BOLD, 18, c.fit(Face.BOLD, 18, figures.get(i).value, column - 12), left, y + 24, Palette.TEXT);
			c.text(Face.REGULAR, 13, c.fit(Face.REGULAR, 13, figures.get(i).label, column - 12), left, y + 46, Palette.TEXT_SECONDARY);
		}
		return h;
	}

	private void list(Canvas c, List<WorldStats> stats, float x, float y, float w, float h) {
		int columns = page.tile == 0 ? 1 : Math.max(1, (int) ((w + 8) / (page.tile + 8)));
		Shown now = new Shown(page, search.query(), group, sorts[page.ordinal()], empty, columns);
		if (shownStats == null || shownStats.getLast() != stats.getLast() || !now.equals(shown)) {
			if (shown != null && !shown.query.equals(now.query)) {
				scroll.top();
			}
			measures = page.measures();
			lines = lines(StatsEntries.of(measures, stats, now.query, now.group, now.sort, now.empty), columns, w);
			shown = now;
			shownStats = stats;
		}
		boolean split = page == Page.GENERAL && stats.size() > 1;
		float top = y;
		if (split) {
			String[] titles = {t("stats.survival"), t("stats.creative"), t("stats.total")};
			for (int i = 0; i < 3; i++) {
				c.right(Face.MEDIUM, 15, c.fit(Face.MEDIUM, 15, titles[i], COLUMN - 12), x + w - 14 - (2 - i) * COLUMN, y + 12,
					i == 2 ? Palette.TEXT_SECONDARY : Palette.ACCENT);
			}
			top += 28;
		}
		float from = top;
		float height = y + h - top;
		if (lines.isEmpty()) {
			c.icon(page.icon, x + w / 2, top + height / 2 - 30, 44, Palette.TEXT_MUTED);
			c.centered(Face.REGULAR, 16, t(search.isEmpty() ? "stats.nothing" : "options.nothing"),
				x + w / 2, top + height / 2 + 16, Palette.TEXT_SECONDARY);
			return;
		}
		Line last = lines.getLast();
		float at = scroll.draw(ui, x + w + 10, top, height, last.top + last.height);
		ui.clip(x, top, w, height, () -> {
			for (Line line : lines) {
				float lineY = from + line.top - at;
				if (lineY + line.height < from || lineY > from + height) {
					continue;
				}
				if (line.heading != null) {
					c.text(Face.MEDIUM, 17, c.fit(Face.MEDIUM, 17, line.heading, w - 8), x + 4, lineY + HEADING / 2, Palette.ACCENT);
				} else if (page == Page.GENERAL) {
					row(c, line.entries.getFirst(), x, lineY, w);
				} else {
					tiles(c, line.entries, columns, x, lineY, w);
				}
			}
			mobs.show(c, x, from, w, height);
		});
	}

	private List<Line> lines(List<StatsEntries.Section> sections, int columns, float w) {
		List<Line> made = new ArrayList<>();
		float top = 0;
		for (StatsEntries.Section section : sections) {
			if (!section.title().isEmpty()) {
				made.add(new Line(section.title(), List.of(), top, HEADING));
				top += HEADING;
			}
			float height = page == Page.GENERAL ? ROW + 4 : (w + 8) / columns;
			List<StatsEntries.Entry> entries = section.entries();
			for (int i = 0; i < entries.size(); i += columns) {
				made.add(new Line(null, entries.subList(i, Math.min(entries.size(), i + columns)), top, height));
				top += height;
			}
		}
		return made;
	}

	private void row(Canvas c, StatsEntries.Entry entry, float x, float y, float w) {
		long[] values = entry.counts()[0];
		float middle = y + ROW / 2;
		c.rounded(x, y, w, ROW, 10, 0x12FFFFFF);
		c.text(Face.REGULAR, 15, c.fit(Face.REGULAR, 15, entry.name(), w - values.length * COLUMN - 34), x + 14, middle, Palette.TEXT);
		for (int i = 0; i < values.length; i++) {
			boolean total = values.length > 1 && i == values.length - 1;
			c.right(Face.MEDIUM, 16, c.fit(Face.MEDIUM, 16, StatsEntries.format(entry.id(), values[i]), COLUMN - 8),
				x + w - 14 - (values.length - 1 - i) * COLUMN, middle, total ? Palette.TEXT_SECONDARY : Palette.TEXT);
		}
	}

	private void tiles(Canvas c, List<StatsEntries.Entry> entries, int columns, float x, float y, float w) {
		float side = (w + 8) / columns - 8;
		for (int i = 0; i < entries.size(); i++) {
			StatsEntries.Entry entry = entries.get(i);
			float left = x + i * (side + 8);
			boolean over = !choosing && !asking() && ui.hovering(left, y, side, side);
			c.rounded(left, y, side, side, 10, over ? 0x2EFFFFFF : 0x12FFFFFF);
			if (over) {
				c.outline(left, y, side, side, 10, 2, Palette.ACCENT);
				pointed = entry;
			}
			float middle = left + side / 2;
			if (page == Page.ITEMS) {
				item(c, entry.id(), middle, y + side / 2, Icon.WIDGETS);
				continue;
			}
			EntityType<?> type = StatsEntries.mob(entry.id());
			if (type == null || !mobs.add(c, type, middle, y + side / 2, side * 0.76F)) {
				item(c, entry.id() + "_spawn_egg", middle, y + side / 2, entry.id().equals("minecraft:player") ? Icon.PERSON : Icon.GAMEPAD);
			}
		}
	}

	/** The item at the size Minecraft draws it, where that fits, so its pixels stay whole. */
	private void item(Canvas c, String id, float centerX, float centerY, Icon without) {
		ItemStack stack = stacks.computeIfAbsent(id, StatsScreen::stack);
		if (stack.isEmpty()) {
			c.icon(without, centerX, centerY, 30, Palette.TEXT_MUTED);
			return;
		}
		float side = 16 * Minecraft.getInstance().getWindow().getGuiScale() / c.unit;
		if (side < 34 || side > 66) {
			side = 48;
		}
		var pose = c.graphics.pose();
		pose.pushMatrix();
		pose.translate(
			c.guiExact(Math.round((centerX - side / 2) * c.unit) / c.unit), c.guiExact(Math.round((centerY - side / 2) * c.unit) / c.unit));
		pose.scale(c.guiExact(side) / 16);
		c.graphics.item(stack, 0, 0);
		pose.popMatrix();
	}

	/** Items only get their properties with a world, so in the menu this one is told which model it has. */
	private static ItemStack stack(String id) {
		Item item = StatsEntries.item(id);
		if (item == null) {
			return ItemStack.EMPTY;
		}
		Holder<Item> holder = item.builtInRegistryHolder();
		if (!holder.areComponentsBound()) {
			holder = Holder.direct(item, DataComponentMap.builder().set(DataComponents.ITEM_MODEL, BuiltInRegistries.ITEM.getKey(item)).build());
		}
		return new ItemStack(holder);
	}

	/** Everything that is known of a tile, next to the mouse. */
	private void details(Canvas c, StatsEntries.Entry entry, int columns) {
		float column = columns == 1 ? 100 : 92;
		float names = 20;
		for (StatsEntries.Measure measure : measures) {
			names = Math.max(names, c.textWidth(Face.REGULAR, 15, measure.label()));
		}
		names = Math.min(names, 220);
		float w = Math.max(names + columns * column + 36, Math.min(420, c.textWidth(Face.BOLD, 18, entry.name()) + 36));
		float head = columns == 1 ? 74 : 98;
		float h = head + measures.size() * 27 + 10;
		float x = ui.mouseX() + 20;
		if (x + w > c.width - 10) {
			x = Math.max(10, ui.mouseX() - w - 16);
		}
		float y = Math.clamp(ui.mouseY() + 16, 10, Math.max(10, c.height - h - 10));
		c.rounded(x, y, w, h, 12, 0xFA1E1B28);
		c.outline(x, y, w, h, 12, 1, Palette.BORDER);
		c.text(Face.BOLD, 18, c.fit(Face.BOLD, 18, entry.name(), w - 36), x + 18, y + 25, Palette.TEXT);
		c.text(Face.REGULAR, 13, c.fit(Face.REGULAR, 13, entry.id(), w - 36), x + 18, y + 47, Palette.TEXT_MUTED);
		float right = x + w - 18;
		if (columns > 1) {
			String[] titles = {t("stats.survival"), t("stats.creative"), t("stats.total")};
			for (int i = 0; i < columns; i++) {
				c.right(Face.MEDIUM, 13, c.fit(Face.MEDIUM, 13, titles[i], column - 8), right - (columns - 1 - i) * column, y + 80,
					i == columns - 1 ? Palette.TEXT_SECONDARY : Palette.ACCENT);
			}
		}
		for (int m = 0; m < measures.size(); m++) {
			float middle = y + head + m * 27 + 10;
			c.text(Face.REGULAR, 15, c.fit(Face.REGULAR, 15, measures.get(m).label(), names), x + 18, middle, Palette.TEXT_SECONDARY);
			for (int i = 0; i < columns; i++) {
				long value = entry.counts()[m][i];
				c.right(Face.MEDIUM, 15, LumaTitleScreen.number(value), right - (columns - 1 - i) * column, middle,
					value == 0 ? Palette.TEXT_MUTED : Palette.TEXT);
			}
		}
	}

	/** The game's own name for it, or one made from the id when the mod it came from is gone. */
	static String name(String id, String... kinds) {
		String key = id.replace(':', '.').replace('/', '.');
		for (String kind : kinds) {
			if (Language.getInstance().has(kind + key)) {
				return I18n.get(kind + key);
			}
		}
		String words = id.substring(id.indexOf(':') + 1).replace('_', ' ').replace('/', ' ');
		return words.isEmpty() ? id : Character.toUpperCase(words.charAt(0)) + words.substring(1);
	}
}
