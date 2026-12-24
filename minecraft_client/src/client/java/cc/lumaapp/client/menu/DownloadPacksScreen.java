package cc.lumaapp.client.menu;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.mc.Game;
import cc.lumaapp.client.mc.Texture;
import cc.lumaapp.client.packs.Downloads;
import cc.lumaapp.client.packs.Modrinth;
import cc.lumaapp.client.packs.PackKind;
import cc.lumaapp.client.packs.ProjectPictures;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.text.NumberFormat;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import net.minecraft.client.gui.screens.ConfirmLinkScreen;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/** Resource packs and shader packs from Modrinth that fit this release, to download without leaving the game. */
public final class DownloadPacksScreen extends PanelScreen {
	private static final float CARD = 112;
	private static final float GAP = 12;
	private static final float FOOTER = 78;
	private static final float BUTTON = 128;
	private static final long TYPING = 350;

	private final PacksScreen packs;
	private final ProjectPictures pictures = new ProjectPictures();
	private final Scroller scroller = new Scroller("found");
	private final NumberFormat numbers;
	private PackKind kind;
	private Modrinth.Sort sort = Modrinth.Sort.POPULAR;
	private final List<Modrinth.Project> found = new ArrayList<>();
	private Set<String> on = Set.of();
	private int total = -1;
	private boolean loading;
	private boolean failed;
	/** Goes up with every new question, so that a late answer to an old one is dropped. */
	private int asked;
	private String query = "";
	private String typed = "";
	private long typedAt;

	public DownloadPacksScreen(PacksScreen packs, PackKind kind) {
		super(SettingRow.own("packs.download_title"), packs, SettingRow.own("packs.download_search"));
		this.packs = packs;
		this.kind = kind;
		Locale language = Locale.forLanguageTag(minecraft.getLanguageManager().getSelected().replace('_', '-'));
		numbers = NumberFormat.getCompactNumberInstance(language, NumberFormat.Style.SHORT);
		again();
	}

	private static String t(String key, Object... values) {
		return I18n.get("luma_client.packs." + key, values);
	}

	@Override
	protected void init() {
		super.init();
		Downloads.look(kind);
	}

	private void show(PackKind next) {
		if (kind != next) {
			kind = next;
			Downloads.look(kind);
			again();
		}
	}

	private void again() {
		asked++;
		found.clear();
		total = -1;
		loading = false;
		scroller.top();
		more();
	}

	private void retry() {
		Downloads.look(kind);
		more();
	}

	private void more() {
		if (loading || total >= 0 && found.size() >= total) {
			return;
		}
		loading = true;
		failed = false;
		int question = asked;
		int offset = found.size();
		PackKind wanted = kind;
		String words = query;
		Modrinth.Sort order = sort;
		Thread.ofVirtual().name("luma pack search").start(() -> {
			try {
				Modrinth.Page page = Modrinth.search(wanted, words, order, offset);
				minecraft.execute(() -> answer(question, page));
				addPictures(page);
			} catch (IOException | InterruptedException | RuntimeException e) {
				LumaClient.LOGGER.warn("Could not ask Modrinth for packs", e);
				minecraft.execute(() -> answer(question, null));
			}
		});
	}

	/** Without its pictures a page is still a page. */
	private void addPictures(Modrinth.Page page) throws InterruptedException {
		try {
			if (!page.projects().isEmpty()) {
				pictures.add(Modrinth.pictures(page.projects().stream().map(Modrinth.Project::id).toList()));
			}
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.debug("Could not find the pictures of packs", e);
		}
	}

	private void answer(int question, Modrinth.@Nullable Page page) {
		if (question != asked) {
			return;
		}
		loading = false;
		failed = page == null;
		if (page == null) {
			return;
		}
		Set<String> known = new HashSet<>();
		found.forEach(project -> known.add(project.id()));
		page.projects().stream().filter(project -> known.add(project.id())).forEach(found::add);
		// The list can shift while the player scrolls; an empty page is the end whatever the total was.
		total = page.projects().size() < Modrinth.PAGE ? found.size() : page.total();
	}

	private void listen() {
		String now = search.query();
		if (!now.equals(typed)) {
			typed = now;
			typedAt = Util.getMillis();
		}
		if (!typed.equals(query) && Util.getMillis() - typedAt > TYPING) {
			query = typed;
			again();
		}
	}

	@Override
	protected void content(Canvas c, float x, float y, float w, float h) {
		listen();
		pictures.nextFrame();
		on = Set.copyOf(packs.chosen());
		c.text(Face.BOLD, 25, c.fit(Face.BOLD, 25, title.getString(), w - 420), x + 28, y + 36, Palette.TEXT);
		c.text(Face.REGULAR, 15, c.fit(Face.REGULAR, 15, t("download_from"), w - 420), x + 28, y + 64, Palette.TEXT_SECONDARY);
		search.draw(ui, x + w - 28 - 320, y + 26, 320, 44);

		float tabs = y + 90;
		tab(c, PackKind.RESOURCE_PACK, Icon.LAYERS, I18n.get("luma_client.options.packs"), x + 28, tabs, 210);
		tab(c, PackKind.SHADER, Icon.SHADERS, I18n.get("luma_client.options.shaders"), x + 248, tabs, 210);
		ui.choice("sort", t("sort"), t("sort_" + sort.name().toLowerCase(Locale.ROOT)), x + w - 28 - 280, tabs + 21, 280, this::sort);

		float top = y + 148;
		if (kind == PackKind.SHADER && !Neighbours.hasIris()) {
			c.rounded(x + 28, top, w - 56, 40, 12, 0x24FFC15E);
			c.icon(Icon.WARNING, x + 48, top + 20, 18, Palette.WARNING);
			c.text(Face.REGULAR, 15, c.fit(Face.REGULAR, 15, t("needs_iris"), w - 110), x + 66, top + 20, Palette.WARNING);
			top += 52;
		}
		list(c, x + 28, top, w - 56, y + h - FOOTER - top);

		c.fill(x + 1, y + h - FOOTER + 8, w - 2, 1, 0x1AECEAF4);
		float buttonY = y + h - 57;
		ui.button("folder", I18n.get("luma_client.packs.folder"), x + 28, buttonY, 220, 44, false, this::openFolder);
		if (kind == PackKind.SHADER && Neighbours.hasIris()) {
			ui.button("choose shader", t("choose_shader"), x + 260, buttonY, 240, 44, false, this::openShaders);
		}
		ui.button("done", I18n.get("gui.back"), x + w - 28 - 220, buttonY, 220, 44, true, this::onClose);
	}

	private void sort(int step) {
		Modrinth.Sort[] all = Modrinth.Sort.values();
		sort = all[Math.floorMod(sort.ordinal() + step, all.length)];
		again();
	}

	private void openFolder() {
		Path folder = kind.folder();
		if (Files.isDirectory(folder) || folder.toFile().mkdirs()) {
			Game.openFolder(folder);
		}
	}

	private void openShaders() {
		Screen shaders = Neighbours.shaders(this);
		if (shaders != null) {
			minecraft.gui.setScreen(shaders);
		}
	}

	private void tab(Canvas c, PackKind which, Icon icon, String label, float x, float y, float w) {
		String id = "tab " + which.name().toLowerCase(Locale.ROOT);
		float hover = ui.area(id, label, x, y, w, 42, () -> show(which));
		float chosen = ui.ease("chosen " + id, which == kind ? 1 : 0, 16);
		c.rounded(x, y, w, 42, 12, Palette.mix(Palette.mix(0x12FFFFFF, 0x26FFFFFF, hover), Palette.ACCENT_SUBTLE, chosen));
		c.icon(icon, x + 24, y + 21, 20, Palette.mix(Palette.TEXT_MUTED, Palette.ACCENT, chosen));
		c.text(Face.MEDIUM, 16, c.fit(Face.MEDIUM, 16, label, w - 54), x + 44, y + 21,
			Palette.mix(Palette.TEXT_SECONDARY, Palette.TEXT, Math.max(hover, chosen)));
	}

	private void list(Canvas c, float x, float y, float w, float room) {
		if (found.isEmpty()) {
			float middle = x + w / 2;
			boolean busy = loading || !typed.equals(query);
			c.icon(failed ? Icon.CLOUD : Icon.SEARCH, middle, y + 100, 44, Palette.TEXT_MUTED);
			String text = busy ? t("searching") : failed ? t("no_answer") : I18n.get("luma_client.options.nothing");
			c.centered(Face.REGULAR, 17, c.fit(Face.REGULAR, 17, text, w - 40), middle, y + 146, Palette.TEXT_SECONDARY);
			if (failed && !busy) {
				ui.button("again", t("again"), middle - 90, y + 176, 180, 44, true, this::retry);
			}
			return;
		}
		int columns = w > 860 ? 2 : 1;
		float card = (w - GAP * (columns - 1)) / columns;
		int rows = (found.size() + columns - 1) / columns;
		boolean end = !loading && !failed;
		float all = rows * (CARD + GAP) + (end ? 0 : 56);
		float scroll = scroller.draw(ui, x + w + 8, y, room, all);
		ui.clip(x - 4, y, w + 8, room, () -> {
			for (int i = 0; i < found.size(); i++) {
				float at = y + i / columns * (CARD + GAP) - scroll;
				if (at + CARD > y && at < y + room) {
					card(c, found.get(i), x + i % columns * (card + GAP), at, card);
				}
			}
			float below = y + rows * (CARD + GAP) - scroll;
			if (failed) {
				ui.button("again", t("again"), x + w / 2 - 90, below + 2, 180, 40, false, this::retry);
			} else if (loading) {
				c.centered(Face.REGULAR, 15, t("searching"), x + w / 2, below + 22, Palette.TEXT_MUTED);
			}
		});
		if (!failed && scroll + room > all - 2 * (CARD + GAP)) {
			more();
		}
	}

	private void card(Canvas c, Modrinth.Project project, float x, float y, float w) {
		String id = project.id();
		float hover = ui.area("project " + id, project.title(), x, y, w, CARD, () -> ConfirmLinkScreen.confirmLinkNow(this, Modrinth.page(kind, project), true));
		c.rounded(x, y, w, CARD, 14, Palette.mix(0xFF221E2D, 0xFF2D2739, hover));
		Texture picture = pictures.of(id);
		if (picture == null) {
			c.rounded(x + 14, y + 16, 80, 80, 12, 0x1FFFFFFF);
			c.icon(kind == PackKind.SHADER ? Icon.SHADERS : Icon.LAYERS, x + 54, y + 56, 34, Palette.TEXT_MUTED);
		} else {
			c.image(picture, x + 14, y + 16, 80, 80);
		}
		float left = x + 108;
		float room = w - 108 - BUTTON - 28;
		c.text(Face.MEDIUM, 17, c.fit(Face.MEDIUM, 17, project.title(), room), left, y + 24, Palette.TEXT);
		c.text(Face.REGULAR, 14, c.fit(Face.REGULAR, 14, t("made_by", project.author(), numbers.format(project.downloads())), room),
			left, y + 46, Palette.TEXT_MUTED);
		Downloads.Download download = Downloads.of(id);
		if (download != null && download.failed()) {
			c.text(Face.REGULAR, 14, c.fit(Face.REGULAR, 14, t("download_failed"), room), left, y + 70, Palette.DANGER);
		} else {
			float at = y + 69;
			for (String line : c.wrap(Face.REGULAR, 14, project.description(), room, 2)) {
				c.text(Face.REGULAR, 14, line, left, at, Palette.TEXT_SECONDARY);
				at += 19;
			}
		}
		action(c, id, download, x + w - BUTTON - 14, y + CARD / 2);
	}

	/** What can be done with a pack now: download it, stop that, or put it to use. */
	private void action(Canvas c, String id, Downloads.@Nullable Download download, float x, float middle) {
		float y = middle - 20;
		if (download != null && !download.failed()) {
			float hover = ui.area("cancel " + id, I18n.get("gui.cancel"), x, y, BUTTON, 40, () -> Downloads.cancel(id));
			c.rounded(x, y, BUTTON, 40, 12, Palette.mix(0x1FFFFFFF, 0x38FFFFFF, hover));
			String text = hover > 0.5F ? I18n.get("gui.cancel") : Math.round(download.progress() * 100) + "%";
			c.centered(Face.MEDIUM, 16, c.fit(Face.MEDIUM, 16, text, BUTTON - 16), x + BUTTON / 2, middle - 3, Palette.TEXT);
			c.rounded(x + 14, middle + 11, BUTTON - 28, 4, 2, 0x33FFFFFF);
			float done = (BUTTON - 28) * download.progress();
			if (done > 4) {
				c.rounded(x + 14, middle + 11, done, 4, 2, Palette.ACCENT);
			}
			return;
		}
		String file = Downloads.installed(kind, id);
		if (file == null) {
			ui.button("download " + id, t(download == null ? "download" : "again"), x, y, BUTTON, 40, false, () -> Downloads.start(kind, id));
		} else if (kind == PackKind.SHADER && Neighbours.hasIris()) {
			ui.button("use " + id, t("choose"), x, y, BUTTON, 40, true, this::openShaders);
		} else if (kind == PackKind.RESOURCE_PACK && !on.contains(PacksScreen.idOf(file))) {
			ui.button("use " + id, t("turn_on"), x, y, BUTTON, 40, true, () -> turnOn(file));
		} else {
			c.icon(Icon.CHECK, x + 14, middle, 20, Palette.SUCCESS);
			c.text(Face.MEDIUM, 15, c.fit(Face.MEDIUM, 15, t(kind == PackKind.SHADER ? "downloaded" : "is_on"), BUTTON - 32),
				x + 30, middle, Palette.TEXT_SECONDARY);
		}
	}

	private void turnOn(String file) {
		if (!packs.turnOn(file)) {
			onClose();
		}
	}

	@Override
	protected void scrolled(float amount) {
		scroller.by(amount);
	}

	@Override
	public void removed() {
		super.removed();
		pictures.close();
	}

	/** The screen this one was opened from; for the client's own checks. */
	public PacksScreen packs() {
		return packs;
	}

	/** The ids of the projects in the list; for the client's own checks. */
	public List<String> projects() {
		return found.stream().map(Modrinth.Project::id).toList();
	}
}
