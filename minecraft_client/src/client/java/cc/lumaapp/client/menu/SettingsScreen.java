package cc.lumaapp.client.menu;

import cc.lumaapp.client.mc.Game;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import com.mojang.blaze3d.platform.InputConstants;
import java.util.ArrayList;
import java.util.EnumMap;
import java.util.List;
import java.util.Map;
import net.minecraft.client.KeyMapping;
import net.minecraft.client.TextureFilteringMethod;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.input.CharacterEvent;
import net.minecraft.client.input.KeyEvent;
import net.minecraft.client.input.MouseButtonEvent;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.network.chat.Component;
import org.jspecify.annotations.Nullable;

/** The game's options and the client's own, on one screen that can be searched. */
public final class SettingsScreen extends PanelScreen implements SettingRow.Key.Catcher {
	private static final float RAIL = 252;
	private static final float HELP = 66;

	private final Map<SettingsPage, List<SettingRow>> pages = new EnumMap<>(SettingsPage.class);
	private final Scroller scroller = new Scroller("settings");
	private SettingsPage page;
	private String lastQuery = "";
	private @Nullable KeyMapping waiting;
	private boolean muted;

	private int mipmaps;
	private int anisotropy;
	private TextureFilteringMethod filtering;

	public SettingsScreen(@Nullable Screen parent, SettingsPage page) {
		super(SettingRow.own("options.title"), parent, SettingRow.own("options.search"));
		this.page = page;
		for (SettingsPage each : SettingsPage.values()) {
			pages.put(each, each.rows(this));
		}
		minecraft.getGpuWarnlistManager().resetWarnings();
		rememberTextures();
	}

	private static String t(String key, Object... values) {
		return I18n.get("luma_client." + key, values);
	}

	void open(Screen screen) {
		minecraft.gui.setScreen(screen);
	}

	public void show(SettingsPage next) {
		page = next;
		waitFor(null);
		search.clear();
		scroller.top();
	}

	private List<SettingRow> rows() {
		String query = search.query();
		if (query.isEmpty()) {
			return pages.get(page);
		}
		List<SettingRow> found = new ArrayList<>();
		for (SettingsPage each : SettingsPage.values()) {
			List<SettingRow> matching = pages.get(each).stream().filter(row -> row.matches(query))
				.filter(row -> found.stream().noneMatch(other -> other.id.equals(row.id))).toList();
			if (!matching.isEmpty()) {
				found.add(new SettingRow.Heading(each.label()));
				found.addAll(matching);
			}
		}
		return found;
	}

	@Override
	protected void content(Canvas c, float x, float y, float w, float h) {
		c.text(Face.BOLD, 25, t("options.title"), x + 28, y + 42, Palette.TEXT);
		rail(c, x + 14, y + 80, y + h);

		float left = x + RAIL + 16;
		float width = w - RAIL - 40;
		boolean searching = !search.query().isEmpty();
		if (!search.query().equals(lastQuery)) {
			lastQuery = search.query();
			scroller.top();
		}
		c.text(Face.BOLD, 22, c.fit(Face.BOLD, 22, searching ? t("options.results") : page.label().getString(), width - 340),
			left + 4, y + 42, Palette.TEXT);
		search.draw(ui, left + width - 320, y + 20, 320, 44);

		List<SettingRow> rows = rows();
		float top = y + 80;
		float room = h - 80 - HELP - 12;
		float all = 0;
		for (SettingRow row : rows) {
			all += row.height();
		}
		float scroll = scroller.draw(ui, left + width + 7, top, room, all);
		SettingRow[] pointed = new SettingRow[1];
		ui.clip(left - 4, top, width + 8, room, () -> {
			float at = top - scroll;
			for (SettingRow row : rows) {
				if (at + row.height() > top && at < top + room) {
					row.draw(ui, left, at, width);
					if (ui.hovering(left, at, width, row.height()) || ui.isFocused(row.id) || ui.holding(row.id)) {
						pointed[0] = row;
					}
				}
				at += row.height();
			}
		});
		if (rows.isEmpty()) {
			c.icon(Icon.SEARCH, left + width / 2, top + 120, 44, Palette.TEXT_MUTED);
			c.centered(Face.REGULAR, 17, t("options.nothing"), left + width / 2, top + 166, Palette.TEXT_SECONDARY);
		}
		help(c, pointed[0], left, y + h - HELP, width);
		if (minecraft.getGpuWarnlistManager().isShowingWarning()) {
			graphicsWarning();
		}
	}

	private void rail(Canvas c, float x, float y, float bottom) {
		float h = bottom - y;
		c.fill(x + RAIL - 6, y - 60, 1, h + 40, 0x1AECEAF4);
		boolean shaders = Neighbours.hasIris();
		int links = shaders ? 2 : 1;
		float step = Math.min(50, (h - 86) / (SettingsPage.values().length + links + 0.4F));
		float w = RAIL - 20;
		for (SettingsPage each : SettingsPage.values()) {
			boolean on = each == page && search.query().isEmpty();
			railRow(c, "page " + each.id, each.icon, each.label().getString(), x, y, w, step - 4, on, false, () -> show(each));
			y += step;
		}
		y += step * 0.2F;
		c.fill(x + 8, y - 2, w - 16, 1, 0x1AECEAF4);
		y += step * 0.2F;
		railRow(c, "packs", Icon.LAYERS, t("options.packs"), x, y, w, step - 4, false, true, () -> open(new PacksScreen(this)));
		if (shaders) {
			railRow(c, "shaders", Icon.SHADERS, t("options.shaders"), x, y + step, w, step - 4, false, true, () -> openShaders(this));
		}
		ui.button("done", I18n.get("gui.done"), x, bottom - 64, w, 46, true, this::onClose);
	}

	private void railRow(
		Canvas c, String id, Icon icon, String label, float x, float y, float w, float h, boolean on, boolean leaves, Runnable action
	) {
		float hover = ui.area(id, label, x, y, w, h, action);
		float chosen = ui.ease("chosen " + id, on ? 1 : 0, 16);
		c.rounded(x, y, w, h, 11, Palette.mix(Palette.fade(0x1FFFFFFF, hover), Palette.ACCENT_SUBTLE, chosen));
		c.icon(icon, x + 25, y + h / 2, 21, Palette.mix(Palette.mix(Palette.TEXT_MUTED, Palette.TEXT, hover), Palette.ACCENT, chosen));
		c.text(Face.MEDIUM, 16, c.fit(Face.MEDIUM, 16, label, w - (leaves ? 84 : 60)), x + 48, y + h / 2,
			Palette.mix(Palette.TEXT_SECONDARY, Palette.TEXT, Math.max(hover, chosen)));
		if (leaves) {
			c.icon(Icon.CHEVRON, x + w - 18, y + h / 2, 19, Palette.TEXT_MUTED);
		}
	}

	private void help(Canvas c, @Nullable SettingRow row, float x, float y, float w) {
		c.fill(x, y, w, 1, 0x1AECEAF4);
		boolean restart = minecraft.options.isRestartRequiredToApplyVideoSettings();
		String text = row == null ? "" : row.help();
		int color = Palette.TEXT_SECONDARY;
		if (text.isEmpty()) {
			text = restart ? I18n.get("options.restartRequired") : t("options.help");
			color = restart ? Palette.WARNING : Palette.TEXT_MUTED;
		}
		List<String> lines = c.wrap(Face.REGULAR, 15, text, w - 16, 2);
		float middle = y + HELP / 2 - (lines.size() - 1) * 10.5F;
		for (String line : lines) {
			c.text(Face.REGULAR, 15, line, x + 4, middle, color);
			middle += 21;
		}
	}

	/** Opens the shader packs of Iris. */
	void openShaders(Screen from) {
		Screen screen = Neighbours.shaders(from);
		if (screen != null) {
			open(screen);
		}
	}

	/** The game warns about this option on some graphics cards before it goes on. */
	private void graphicsWarning() {
		var manager = minecraft.getGpuWarnlistManager();
		manager.dismissWarning();
		Component option = Component.translatable("options.improvedTransparency");
		ask(I18n.get("options.graphics.warning.title"), I18n.get("options.graphics.warning.message", option.getString(), option.getString()),
			I18n.get("options.graphics.warning.accept"),
			() -> {
				minecraft.options.improvedTransparency().set(true);
				minecraft.levelExtractor.allChanged();
			},
			() -> minecraft.options.improvedTransparency().set(false));
	}

	void resetKeys() {
		ask(t("options.keys.reset"), t("options.keys.reset.message"), I18n.get("controls.reset"), () -> {
			for (KeyMapping key : minecraft.options.keyMappings) {
				key.setKey(key.getDefaultKey());
			}
			KeyMapping.resetMapping();
			minecraft.options.save();
		}, () -> { });
	}

	void chooseLanguage(String code) {
		minecraft.getLanguageManager().setSelected(code);
		minecraft.options.languageCode = code;
		minecraft.options.save();
		minecraft.reloadResourcePacks();
	}

	@Override
	public @Nullable KeyMapping waiting() {
		return waiting;
	}

	/** The next key or mouse button goes to {@code key}. Typing in the search field stops until then. */
	@Override
	public void waitFor(@Nullable KeyMapping key) {
		waiting = key;
		setFocused(key == null ? search.box : null);
	}

	/** Takes a key the player presses for a key bind, before the game itself acts on it. */
	public boolean catchKey(KeyEvent event) {
		if (waiting == null) {
			return false;
		}
		InputConstants.Key pressed = InputConstants.getKey(event);
		boolean clears = event.key() == InputConstants.KEY_ESCAPE;
		if (clears || !pressed.equals(InputConstants.UNKNOWN)) {
			SettingRow.Key.bind(waiting, clears ? InputConstants.UNKNOWN : pressed);
			muted = true;
			waitFor(null);
		}
		return true;
	}

	@Override
	public boolean mouseClicked(MouseButtonEvent event, boolean doubleClick) {
		if (waiting != null) {
			SettingRow.Key.bind(waiting, InputConstants.Type.MOUSE.getOrCreate(event.button()));
			waitFor(null);
			return true;
		}
		return super.mouseClicked(event, doubleClick);
	}

	/** A key held down after it was caught would otherwise be typed into the search field. */
	@Override
	public boolean keyPressed(KeyEvent event) {
		return muted || super.keyPressed(event);
	}

	@Override
	public boolean charTyped(CharacterEvent event) {
		return muted || super.charTyped(event);
	}

	@Override
	public boolean keyReleased(KeyEvent event) {
		muted = false;
		return super.keyReleased(event);
	}

	@Override
	protected void scrolled(float amount) {
		scroller.by(amount);
	}

	private void rememberTextures() {
		mipmaps = minecraft.options.mipmapLevels().get();
		anisotropy = minecraft.options.maxAnisotropyBit().get();
		filtering = minecraft.options.textureFiltering().get();
	}

	@Override
	public void onClose() {
		minecraft.getWindow().changeFullscreenVideoMode();
		super.onClose();
	}

	/** Textures are only made again on the way out, as the game does it. */
	@Override
	public void removed() {
		waiting = null;
		super.removed();
		int before = mipmaps;
		int beforeAnisotropy = anisotropy;
		TextureFilteringMethod beforeFiltering = filtering;
		rememberTextures();
		if (before != mipmaps || beforeAnisotropy != anisotropy || beforeFiltering != filtering) {
			minecraft.updateMaxMipLevel(mipmaps);
			minecraft.delayTextureReload();
		}
	}

	/** The name of every row on every page; for the client's own checks. */
	public List<String> names() {
		return pages.values().stream().flatMap(List::stream).map(SettingRow::name).toList();
	}

	/** Opens Minecraft's own options, where other mods put their buttons. */
	void openVanilla() {
		open(Game.options(this));
	}
}
