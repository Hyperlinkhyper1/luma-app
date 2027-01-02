package cc.lumaapp.client.menu;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.hud.HudModule;
import cc.lumaapp.client.hud.HudOverlay;
import cc.lumaapp.client.mc.Game;
import cc.lumaapp.client.mc.OwnScreen;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import com.mojang.blaze3d.platform.InputConstants;
import java.util.EnumMap;
import java.util.List;
import java.util.Map;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.input.KeyEvent;
import net.minecraft.client.input.MouseButtonEvent;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.network.chat.Component;
import org.jspecify.annotations.Nullable;

/**
 * The overlay editor: the HUD over the blurred game, dragged into place between guide lines, with the
 * buttons in a bar at the bottom. Nothing is kept until the screen closes, so Cancel can put it all back.
 */
public final class ClientSettingsScreen extends OwnScreen {
	private enum Card {
		NONE, PARTS, HELP
	}

	private static final float SNAP = 6;
	/** How far the mouse goes before a press becomes a drag. */
	private static final float STILL = 2;
	private static final float BUTTON = 54;
	private static final float WIDE = 210;
	private static final float GAP = 14;
	private static final float HELP_WIDTH = 560;
	private static final float PARTS_WIDTH = 828;

	private final @Nullable Screen parent;
	private final Ui ui = new Ui();
	private final Map<HudModule, ClientConfig.Placement> before = new EnumMap<>(HudModule.class);
	private final Map<HudModule, float[]> places = new EnumMap<>(HudModule.class);
	private Card card = Card.NONE;
	private float @Nullable [] cardBounds;
	private @Nullable HudModule dragging;
	private @Nullable HudModule selected;
	private boolean moved;
	private float pressX;
	private float pressY;
	private float grabX;
	private float grabY;
	private @Nullable Canvas hud;

	public ClientSettingsScreen(@Nullable Screen parent) {
		super(Component.translatable("luma_client.settings.title"));
		this.parent = parent;
		for (HudModule module : HudModule.values()) {
			ClientConfig.Placement now = module.placement();
			before.put(module, new ClientConfig.Placement(now.on, now.x, now.y));
		}
	}

	private static String t(String key) {
		return I18n.get("luma_client." + key);
	}

	@Override
	public boolean isPauseScreen() {
		return parent != null && parent.isPauseScreen();
	}

	@Override
	protected void draw(GuiGraphicsExtractor graphics) {
		Canvas c = new Canvas(graphics);
		ui.begin(c);
		if (minecraft.level == null) {
			Backdrop.draw(c, width, height, 0, 0, 0);
		}
		graphics.nextStratum();
		Backdrop.blur(graphics);
		c.fill(0, 0, c.width + 1, c.height + 1, 0x80100D18);
		hud = HudModule.canvas(graphics);
		if (dragging != null) {
			moved |= Math.hypot(hud.mouseX() - pressX, hud.mouseY() - pressY) > STILL;
			if (moved) {
				drag(hud, dragging);
			}
		}
		guides(hud);
		modules(hud, c);
		c.alpha(ui.ease("controls", dragging == null ? 1 : 0.12F, 14));
		controls(c);
		c.alpha(1);
		ui.end();
	}

	/** The lines a part snaps to: the middle of the screen and its edges. */
	private void guides(Canvas c) {
		float[] at = dragging == null || !moved ? null : HudOverlay.place(c, dragging);
		upright(c, 0.5F, at != null && near(at[0], 0));
		upright(c, c.width / 2, at != null && near(at[0] + at[2] / 2, c.width / 2));
		upright(c, c.width - 0.5F, at != null && near(at[0] + at[2], c.width));
		level(c, 0.5F, at != null && near(at[1], 0));
		level(c, c.height / 2, at != null && near(at[1] + at[3] / 2, c.height / 2));
		level(c, c.height - 0.5F, at != null && near(at[1] + at[3], c.height));
	}

	private static boolean near(float a, float b) {
		return Math.abs(a - b) < 0.5F;
	}

	private static void upright(Canvas c, float x, boolean snapped) {
		c.fill(x - 0.5F, 0, 1, c.height + 1, snapped ? Palette.ACCENT : 0x30ECEAF4);
	}

	private static void level(Canvas c, float y, boolean snapped) {
		c.fill(0, y - 0.5F, c.width + 1, 1, snapped ? Palette.ACCENT : 0x30ECEAF4);
	}

	/** The modules have a size of their own, so everything here is in the units of {@code c}, not of the buttons. */
	private void modules(Canvas c, Canvas screen) {
		HudModule pointed = dragging == null && card == Card.NONE ? at(c.mouseX(), c.mouseY()) : dragging;
		places.clear();
		places.putAll(HudOverlay.layout(c, module -> true, moved ? dragging : null));
		for (Map.Entry<HudModule, float[]> entry : places.entrySet()) {
			HudModule module = entry.getKey();
			float[] at = entry.getValue();
			module.draw(c, at[0], at[1], new float[] {at[2], at[3]});
			boolean marked = module == pointed || module == selected;
			if (marked) {
				frame(c, at);
			}
		}
		if (pointed != null && places.containsKey(pointed)) {
			float scale = c.unit / screen.unit;
			float[] at = places.get(pointed);
			name(screen, pointed.title(), new float[] {at[0] * scale, at[1] * scale, at[2] * scale, at[3] * scale});
		}
	}

	/** One pixel around a part, inside the screen where the part is on its edge. */
	private static void frame(Canvas c, float[] at) {
		float left = Math.max(0, at[0] - 1);
		float top = Math.max(0, at[1] - 1);
		float right = Math.min(c.width, at[0] + at[2] + 1);
		float bottom = Math.min(c.height, at[1] + at[3] + 1);
		c.fill(left, top, right - left, 1, Palette.ACCENT);
		c.fill(left, bottom - 1, right - left, 1, Palette.ACCENT);
		c.fill(left, top + 1, 1, bottom - top - 2, Palette.ACCENT);
		c.fill(right - 1, top + 1, 1, bottom - top - 2, Palette.ACCENT);
	}

	private static void name(Canvas c, String title, float[] at) {
		float w = c.textWidth(Face.MEDIUM, 15, title) + 20;
		float x = Math.clamp(at[0] + at[2] / 2 - w / 2, 4, Math.max(4, c.width - w - 4));
		float y = at[1] >= 40 ? at[1] - 36 : at[1] + at[3] + 8;
		c.rounded(x, y, w, 28, 8, 0xF0272232);
		c.text(Face.MEDIUM, 15, title, x + 10, y + 14, Palette.TEXT);
	}

	/** The topmost module here, which is the one drawn last. */
	private @Nullable HudModule at(float x, float y) {
		HudModule found = null;
		for (Map.Entry<HudModule, float[]> entry : places.entrySet()) {
			if (holds(entry.getValue(), x, y)) {
				found = entry.getKey();
			}
		}
		return found;
	}

	private static boolean holds(float[] at, float x, float y) {
		return x >= at[0] && y >= at[1] && x < at[0] + at[2] && y < at[1] + at[3];
	}

	private void drag(Canvas c, HudModule module) {
		float[] size = module.size(c);
		move(c, module, snap(c.mouseX() - grabX, size[0], c.width), snap(c.mouseY() - grabY, size[1], c.height));
	}

	private static float snap(float at, float size, float room) {
		for (float line : new float[] {(room - size) / 2, 0, room - size}) {
			if (Math.abs(at - line) < SNAP) {
				return line;
			}
		}
		return at;
	}

	private static void move(Canvas c, HudModule module, float x, float y) {
		float[] size = module.size(c);
		ClientConfig.Placement placement = module.placement();
		placement.x = Math.clamp(x / Math.max(1, c.width - size[0]), 0, 1);
		placement.y = Math.clamp(y / Math.max(1, c.height - size[1]), 0, 1);
	}

	private void controls(Canvas c) {
		float middle = c.width / 2;
		float toolsY = ui.ease("tools", clear(c, middle - BUTTON / 2, (c.height - BUTTON) / 2, BUTTON), 14);
		square("all settings", Icon.BUILD, null, t("options.title"), middle - BUTTON / 2, toolsY, false, this::settings);
		if (card != Card.NONE) {
			ui.only();
		}
		float w = WIDE * 2 + BUTTON * 2 + GAP * 3;
		float x = middle - w / 2;
		float y = ui.ease("bar", clear(c, x, c.height - BUTTON - 26, w), 14);
		wide("cancel", I18n.get("gui.cancel"), x, y, false, this::cancel);
		x += WIDE + GAP;
		square("help", null, "?", t("editor.help"), x, y, card == Card.HELP, () -> toggle(Card.HELP));
		x += BUTTON + GAP;
		square("parts", Icon.ADD, null, t("editor.parts"), x, y, card == Card.PARTS, () -> toggle(Card.PARTS));
		x += BUTTON + GAP;
		wide("save", t("editor.save"), x, y, true, this::onClose);
		cardBounds = null;
		if (card == Card.PARTS) {
			parts(c, y);
		} else if (card == Card.HELP) {
			help(c, y);
		}
	}

	/** Moves a button up from {@code y} until it covers no module, so that every one can be grabbed. */
	private float clear(Canvas c, float x, float y, float w) {
		if (hud == null) {
			return y;
		}
		float scale = hud.unit / c.unit;
		float free = y;
		boolean moved = true;
		while (moved) {
			moved = false;
			for (Map.Entry<HudModule, float[]> entry : places.entrySet()) {
				float[] at = entry.getValue();
				if (entry.getKey() != dragging && at[0] * scale < x + w && (at[0] + at[2]) * scale > x
					&& at[1] * scale < free + BUTTON && (at[1] + at[3]) * scale > free) {
					free = at[1] * scale - GAP - BUTTON;
					moved = true;
				}
			}
		}
		return free < GAP ? y : free;
	}

	private void frame(float x, float y, float w, float hover, boolean strong) {
		Canvas c = ui.c;
		c.rounded(x, y, w, BUTTON, 14, strong
			? Palette.mix(Palette.ACCENT, Palette.ACCENT_HOVER, hover) : Palette.mix(0xF2201C2B, 0xF2332D45, hover));
		c.outline(x, y, w, BUTTON, 14, 2, strong ? Palette.ACCENT_HOVER : Palette.mix(0x80B49DF5, Palette.ACCENT, hover));
	}

	private void wide(String id, String label, float x, float y, boolean strong, Runnable action) {
		float hover = ui.area(id, label, x, y, WIDE, BUTTON, action);
		frame(x, y, WIDE, hover, strong);
		ui.c.centered(Face.MEDIUM, 19, ui.c.fit(Face.MEDIUM, 19, label, WIDE - 24), x + WIDE / 2, y + BUTTON / 2,
			strong ? Palette.ON_ACCENT : Palette.TEXT);
	}

	private void square(
		String id, @Nullable Icon icon, @Nullable String sign, String label, float x, float y, boolean open, Runnable action
	) {
		float hover = ui.area(id, label, x, y, BUTTON, BUTTON, action);
		frame(x, y, BUTTON, hover, open);
		int color = open ? Palette.ON_ACCENT : Palette.TEXT;
		if (icon != null) {
			ui.c.icon(icon, x + BUTTON / 2, y + BUTTON / 2, 26, color);
		} else {
			ui.c.centered(Face.BOLD, 24, sign, x + BUTTON / 2, y + BUTTON / 2, color);
		}
		if (card == Card.NONE && dragging == null) {
			ui.tip(label, x + BUTTON / 2, y - 22, hover);
		}
	}

	private void toggle(Card wanted) {
		card = card == wanted ? Card.NONE : wanted;
	}

	/** An empty card above the bar. Returns its left and top edge. */
	private float[] card(Canvas c, float barY, float w, float h, String title) {
		float x = (c.width - w) / 2;
		float y = Math.max(8, barY - h - 18);
		cardBounds = new float[] {x, y, w, h};
		c.rounded(x, y, w, h, 18, 0xF217141F);
		c.outline(x, y, w, h, 18, 1, 0x26ECEAF4);
		c.text(Face.BOLD, 21, title, x + 24, y + 34, Palette.TEXT);
		return new float[] {x, y};
	}

	private void parts(Canvas c, float barY) {
		HudModule[] modules = HudModule.values();
		int rows = (modules.length + 2) / 3;
		float[] corner = card(c, barY, PARTS_WIDTH, 74 + rows * 58, t("editor.parts"));
		float w = (PARTS_WIDTH - 56) / 3;
		for (int i = 0; i < modules.length; i++) {
			HudModule module = modules[i];
			ClientConfig.Placement placement = module.placement();
			ui.toggle("module " + module.id, module.icon, module.title(),
				corner[0] + 20 + i % 3 * (w + 8), corner[1] + 62 + i / 3 * 58, w, placement.on, () -> {
					placement.on = !placement.on;
					selected = placement.on ? module : null;
				});
		}
	}

	private void help(Canvas c, float barY) {
		List<String> lines = List.of(t("editor.help.drag"), t("editor.help.remove"), t("editor.help.nudge"), t("editor.help.cancel"));
		float[] corner = card(c, barY, HELP_WIDTH, 72 + lines.size() * 30, t("editor.help"));
		float y = corner[1] + 74;
		for (String line : lines) {
			c.rounded(corner[0] + 24, y - 3, 6, 6, 3, Palette.ACCENT);
			c.text(Face.REGULAR, 16, c.fit(Face.REGULAR, 16, line, HELP_WIDTH - 66), corner[0] + 42, y, Palette.TEXT_SECONDARY);
			y += 30;
		}
	}

	private void settings() {
		if (parent instanceof SettingsScreen) {
			onClose();
		} else {
			minecraft.gui.setScreen(new SettingsScreen(this, SettingsPage.LUMA));
		}
	}

	private void cancel() {
		before.forEach((module, old) -> {
			ClientConfig.Placement placement = module.placement();
			placement.on = old.on;
			placement.x = old.x;
			placement.y = old.y;
		});
		onClose();
	}

	private void remove(HudModule module) {
		module.placement().on = false;
		places.remove(module);
		selected = null;
		dragging = null;
	}

	@Override
	public boolean mouseClicked(MouseButtonEvent event, boolean doubleClick) {
		if (ui.c == null || hud == null) {
			return false;
		}
		float designX = ui.c.toDesign(event.x());
		float designY = ui.c.toDesign(event.y());
		boolean left = Game.isLeft(event.button());
		if (dragging != null || left && ui.click(designX, designY)) {
			return true;
		}
		if (card != Card.NONE) {
			if (cardBounds == null || !holds(cardBounds, designX, designY)) {
				card = Card.NONE;
			}
			return true;
		}
		float x = hud.toDesign(event.x());
		float y = hud.toDesign(event.y());
		HudModule module = at(x, y);
		if (left) {
			selected = module;
			dragging = module;
			moved = false;
			pressX = x;
			pressY = y;
			if (module != null) {
				float[] at = places.get(module);
				grabX = x - at[0];
				grabY = y - at[1];
			}
		} else if (module != null && Game.isRight(event.button())) {
			remove(module);
		}
		return true;
	}

	@Override
	public boolean mouseReleased(MouseButtonEvent event) {
		if (Game.isLeft(event.button())) {
			dragging = null;
		}
		return true;
	}

	@Override
	public boolean keyPressed(KeyEvent event) {
		if (event.key() == InputConstants.KEY_ESCAPE && card != Card.NONE) {
			card = Card.NONE;
			return true;
		}
		if (selected != null && card == Card.NONE && hud != null && places.containsKey(selected)) {
			if (event.key() == InputConstants.KEY_DELETE || event.key() == InputConstants.KEY_BACKSPACE) {
				remove(selected);
				return true;
			}
			float step = event.hasShiftDown() ? 10 : 1;
			float x = event.key() == InputConstants.KEY_LEFT ? -step : event.key() == InputConstants.KEY_RIGHT ? step : 0;
			float y = event.key() == InputConstants.KEY_UP ? -step : event.key() == InputConstants.KEY_DOWN ? step : 0;
			if (x != 0 || y != 0) {
				float[] at = HudOverlay.place(hud, selected);
				move(hud, selected, at[0] + x, at[1] + y);
				return true;
			}
		}
		return ui.key(event) || super.keyPressed(event);
	}

	@Override
	public void onClose() {
		if (parent instanceof LumaTitleScreen && !ClientConfig.get().mainMenu) {
			minecraft.gui.setScreen(new net.minecraft.client.gui.screens.TitleScreen());
			return;
		}
		minecraft.gui.setScreen(parent);
	}

	@Override
	public void removed() {
		dragging = null;
		ClientConfig.save();
	}

	/** Where a button is, in window pixels; for the client's own checks. */
	public float[] middleOf(String id) {
		return ui.middleOf(id);
	}
}
