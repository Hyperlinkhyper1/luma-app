package cc.lumaapp.client.menu;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.hud.HudModule;
import cc.lumaapp.client.hud.HudOverlay;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import java.util.HashMap;
import java.util.Map;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.input.KeyEvent;
import net.minecraft.client.input.MouseButtonEvent;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.network.chat.Component;
import org.jspecify.annotations.Nullable;

/** Switches the client's parts on and off, and lets the HUD be dragged into place. */
public final class ClientSettingsScreen extends Screen {
	private static final float WIDTH = 440;
	private static final float SNAP = 10;

	private final @Nullable Screen parent;
	private final Ui ui = new Ui();
	private final Map<HudModule, float[]> places = new HashMap<>();
	private @Nullable HudModule dragging;
	private float grabX;
	private float grabY;

	public ClientSettingsScreen(@Nullable Screen parent) {
		super(Component.translatable("luma_client.settings.title"));
		this.parent = parent;
	}

	private static String t(String key) {
		return I18n.get("luma_client." + key);
	}

	@Override
	public boolean isPauseScreen() {
		return false;
	}

	@Override
	public void extractBackground(GuiGraphicsExtractor graphics) {
	}

	@Override
	public void extractRenderState(GuiGraphicsExtractor graphics) {
		Canvas c = new Canvas(graphics);
		ui.begin(c);
		if (minecraft.level == null) {
			Night.sky(c, 0, 0);
			Night.snow(c, 0, 0);
		} else {
			c.fill(0, 0, c.width + 1, c.height + 1, 0x66100D18);
		}
		modules(c);
		panel(c);
		ui.end();
	}

	private void modules(Canvas c) {
		if (dragging != null) {
			drag(c, dragging);
		}
		for (HudModule module : HudModule.values()) {
			if (!module.placement().on) {
				places.remove(module);
				continue;
			}
			float[] at = HudOverlay.place(c, module);
			places.put(module, at);
			module.draw(c, at[0], at[1], new float[] {at[2], at[3]});
			boolean over = module == dragging || dragging == null && ui.hovering(at[0], at[1], at[2], at[3]);
			c.outline(at[0] - 3, at[1] - 3, at[2] + 6, at[3] + 6, 10, 1.5F, over ? Palette.ACCENT : 0x59B49DF5);
		}
	}

	private void drag(Canvas c, HudModule module) {
		float[] size = module.size(c);
		float roomX = Math.max(1, c.width - size[0]);
		float roomY = Math.max(1, c.height - size[1]);
		float x = Math.clamp(c.mouseX() - grabX, 0, roomX);
		float y = Math.clamp(c.mouseY() - grabY, 0, roomY);
		if (Math.abs(x - roomX / 2) < SNAP) {
			x = roomX / 2;
			c.fill(c.width / 2 - 0.5F, 0, 1, c.height, 0x80B49DF5);
		}
		if (Math.abs(y - roomY / 2) < SNAP) {
			y = roomY / 2;
			c.fill(0, c.height / 2 - 0.5F, c.width, 1, 0x80B49DF5);
		}
		ClientConfig.Placement placement = module.placement();
		placement.x = x / roomX;
		placement.y = y / roomY;
	}

	private void panel(Canvas c) {
		int rows = HudModule.values().length + 2;
		float step = Math.min(57, (c.height - 196) / rows);
		float h = 180 + rows * step;
		float x = c.width / 2 - WIDTH / 2;
		float y = Math.max(8, c.height / 2 - h / 2);
		float opacity = ui.ease("panel", dragging == null ? 1 : 0.15F, 14);
		c.alpha(opacity);
		c.rounded(x, y, WIDTH, h, 20, 0xF217141F);
		c.outline(x, y, WIDTH, h, 20, 1, 0x26ECEAF4);
		c.text(Face.BOLD, 24, t("settings.title"), x + 26, y + 36, Palette.TEXT);
		c.text(Face.REGULAR, 15, c.fit(Face.REGULAR, 15, t("settings.subtitle"), WIDTH - 52), x + 26, y + 63, Palette.TEXT_SECONDARY);
		float at = y + 88;
		ClientConfig config = ClientConfig.get();
		for (HudModule module : HudModule.values()) {
			ClientConfig.Placement placement = module.placement();
			ui.toggle("module " + module.id, module.icon, module.title(), x + 20, at, WIDTH - 40, placement.on, () -> {
				placement.on = !placement.on;
				ClientConfig.save();
			});
			at += step;
		}
		at += 12;
		ui.toggle("zoom", Icon.ZOOM, t("settings.zoom"), x + 20, at, WIDTH - 40, config.zoom, () -> {
			config.zoom = !config.zoom;
			ClientConfig.save();
		});
		at += step;
		ui.toggle("main menu", Icon.HOME, t("settings.main_menu"), x + 20, at, WIDTH - 40, config.mainMenu, () -> {
			config.mainMenu = !config.mainMenu;
			ClientConfig.save();
		});
		at += step + 12;
		ui.button("done", I18n.get("gui.done"), x + 20, at, WIDTH - 40, 48, true, this::onClose);
		c.alpha(1);
	}

	@Override
	public boolean mouseClicked(MouseButtonEvent event, boolean doubleClick) {
		if (!event.isLeftMouse() || ui.c == null) {
			return false;
		}
		float x = ui.c.toDesign(event.x());
		float y = ui.c.toDesign(event.y());
		if (ui.click(x, y)) {
			return true;
		}
		for (Map.Entry<HudModule, float[]> entry : places.entrySet()) {
			float[] at = entry.getValue();
			if (x >= at[0] && y >= at[1] && x < at[0] + at[2] && y < at[1] + at[3]) {
				dragging = entry.getKey();
				grabX = x - at[0];
				grabY = y - at[1];
				return true;
			}
		}
		return true;
	}

	@Override
	public boolean mouseReleased(MouseButtonEvent event) {
		if (dragging != null) {
			dragging = null;
			ClientConfig.save();
		}
		return true;
	}

	@Override
	public boolean keyPressed(KeyEvent event) {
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
}
