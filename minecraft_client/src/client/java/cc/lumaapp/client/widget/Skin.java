package cc.lumaapp.client.widget;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import java.util.HashMap;
import java.util.Map;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.resources.Identifier;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/**
 * Draws the game's own widgets the way luma's look. It stands in for their
 * sprites, so every screen changes along, those of other mods included.
 */
public final class Skin {
	static final int SWITCH_WIDTH = 20;
	private static final float SWITCH_HEIGHT = 11;
	private static final float RADIUS = 5;
	private static final int PLATE = 0xD91E1B28;
	private static final int PLATE_HOVER = 0xF2352F49;
	private static final int PLATE_DISABLED = 0x8017141F;
	private static final int EDGE = 0x2EECEAF4;
	private static final int EDGE_HOVER = 0xB3B49DF5;
	private static final int EDGE_DISABLED = 0x14ECEAF4;
	private static final int FORGET_AFTER = 250;

	private static final class Eased {
		float value;
		long seen;
	}

	private record Spot(String what, float x, float y, float w, float h) {
	}

	private static final Map<Spot, Eased> EASED = new HashMap<>();
	private static @Nullable GuiGraphicsExtractor graphics;
	private static float alpha = 1;
	private static int plateX;
	private static int plateY;
	private static int plateWidth;
	private static int plateHeight;
	private static boolean slider;

	private Skin() {
	}

	/** Draws in place of a sprite. False when that sprite is not one of ours. */
	public static boolean sprite(GuiGraphicsExtractor onto, Identifier sprite, int x, int y, int w, int h, int color) {
		if (!ClientConfig.get().widgets || !sprite.getNamespace().equals("minecraft") || w <= 0 || h <= 0) {
			return false;
		}
		String name = sprite.getPath();
		if (!name.startsWith("widget/") && !name.startsWith("tooltip/") && !name.equals("popup/background")) {
			return false;
		}
		var pose = onto.pose();
		if (pose.m01() != 0 || pose.m10() != 0 || pose.m00() <= 0 || pose.m11() <= 0) {
			return false;
		}
		graphics = onto;
		alpha = (color >>> 24) / 255.0F;
		Canvas c = Canvas.inGui(onto);
		c.alpha(alpha);
		float scale = pose.m00();
		return draw(c, name, x, y, w, h, pose.m00() * x + pose.m20(), pose.m11() * y + pose.m21(),
			w * pose.m00(), h * pose.m11(), scale);
	}

	private static boolean draw(
		Canvas c, String name, int plainX, int plainY, int plainW, int plainH, float x, float y, float w, float h, float scale
	) {
		boolean lit = name.endsWith("_highlighted");
		float radius = Math.min(RADIUS * scale, Math.min(w, h) / 2);
		switch (name) {
			case "widget/button", "widget/button_highlighted", "widget/realms_button", "widget/realms_button_highlighted" -> {
				remember(plainX, plainY, plainW, plainH);
				plate(c, x, y, w, h, radius, ease("button", x, y, w, h, lit));
			}
			case "widget/button_disabled", "widget/realms_button_disabled" -> {
				remember(plainX, plainY, plainW, plainH);
				c.rounded(x, y, w, h, radius, PLATE_DISABLED);
				c.outline(x, y, w, h, radius, 0.5F, EDGE_DISABLED);
			}
			case "widget/slider", "widget/slider_highlighted" -> {
				remember(plainX, plainY, plainW, plainH);
				slider = true;
				plate(c, x, y, w, h, radius, ease("slider", x, y, w, h, lit));
			}
			case "widget/slider_handle", "widget/slider_handle_highlighted" ->
				handle(c, plainX, plainW, y, h, scale, x - (plainX - plateX) * scale, lit);
			case "widget/text_field", "widget/text_field_highlighted" -> {
				c.rounded(x, y, w, h, radius, 0xE617141F);
				float focus = ease("field", x, y, w, h, lit);
				c.outline(x, y, w, h, radius, 0.5F + 0.5F * focus, Palette.mix(EDGE, Palette.ACCENT, focus));
			}
			case "widget/scroller_background" -> c.rounded(x + w / 2 - 1.5F * scale, y, 3 * scale, h, 1.5F * scale, 0x26ECEAF4);
			case "widget/scroller" -> c.rounded(x + w / 2 - 2 * scale, y, 4 * scale, h, 2 * scale, Palette.ACCENT);
			case "widget/checkbox", "widget/checkbox_highlighted", "widget/checkbox_selected", "widget/checkbox_selected_highlighted" ->
				checkbox(c, x, y, w, h, name.contains("selected"), lit);
			case "widget/tab", "widget/tab_highlighted", "widget/tab_selected", "widget/tab_selected_highlighted" ->
				tab(c, x, y, w, h, scale, name.contains("selected"), lit);
			case "widget/locked_button", "widget/locked_button_highlighted", "widget/locked_button_disabled",
				"widget/unlocked_button", "widget/unlocked_button_highlighted", "widget/unlocked_button_disabled" ->
				lock(c, x, y, w, h, radius, scale, name.startsWith("widget/locked"), lit, name.endsWith("_disabled"));
			case "widget/cross_button", "widget/cross_button_highlighted" -> {
				float hover = ease("cross", x, y, w, h, lit);
				c.rounded(x, y, w, h, Math.min(4 * scale, w / 2), Palette.fade(0x38FFFFFF, hover));
				c.icon(Icon.CLOSE, x + w / 2, y + h / 2, w * 0.8F, Palette.mix(Palette.TEXT_SECONDARY, Palette.TEXT, hover));
			}
			case "popup/background" -> {
				c.rounded(x, y, w, h, 10 * scale, 0xF517141F);
				c.outline(x, y, w, h, 10 * scale, 0.5F, EDGE);
			}
			case "tooltip/background" -> {
				float inset = 7 * scale;
				c.rounded(x + inset, y + inset, w - inset * 2, h - inset * 2, radius, 0xF51E1B28);
				c.outline(x + inset, y + inset, w - inset * 2, h - inset * 2, radius, 0.5F, 0x59B49DF5);
			}
			case "tooltip/frame" -> {
			}
			default -> {
				return false;
			}
		}
		return true;
	}

	private static void plate(Canvas c, float x, float y, float w, float h, float radius, float hover) {
		c.rounded(x, y, w, h, radius, Palette.mix(PLATE, PLATE_HOVER, hover));
		c.outline(x, y, w, h, radius, 0.5F, Palette.mix(EDGE, EDGE_HOVER, hover));
	}

	/** The track along the bottom of the slider, below its text, with the knob on it. */
	private static void handle(
		Canvas c, int plainX, int plainW, float y, float h, float scale, float originX, boolean lit
	) {
		float hover = ease("handle", originX, y, plateWidth, h, lit);
		float value = Math.clamp((plainX - plateX) / (float) Math.max(1, plateWidth - plainW), 0.0F, 1.0F);
		float start = originX + Labels.INSET * scale;
		float length = (plateWidth - Labels.INSET * 2) * scale;
		float middleY = y + h - 5 * scale;
		float thick = 2 * scale;
		float knob = (6 + hover) * scale;
		float at = start + knob / 2 + (length - knob) * value;
		c.rounded(start, middleY - thick / 2, length, thick, thick / 2, 0xFF575070);
		c.rounded(start, middleY - thick / 2, at - start, thick, thick / 2, Palette.ACCENT);
		c.rounded(at - knob / 2, middleY - knob / 2, knob, knob, knob / 2, Palette.mix(Palette.ACCENT, Palette.TEXT, hover));
	}

	private static void checkbox(Canvas c, float x, float y, float w, float h, boolean on, boolean lit) {
		float state = ease("checked", x, y, w, h, on);
		float radius = w * 0.25F;
		c.rounded(x, y, w, h, radius, Palette.mix(PLATE, Palette.ACCENT, state));
		c.outline(x, y, w, h, radius, 0.5F, lit ? Palette.TEXT : Palette.mix(0x66ECEAF4, Palette.ACCENT, state));
		if (state > 0.02F) {
			c.icon(Icon.CHECK, x + w / 2, y + h / 2, w * 0.8F, Palette.fade(Palette.ON_ACCENT, state));
		}
	}

	private static void tab(Canvas c, float x, float y, float w, float h, float scale, boolean selected, boolean lit) {
		float hover = ease("tab", x, y, w, h, lit);
		float inset = 2 * scale;
		int rest = selected ? Palette.ACCENT_SUBTLE : 0x00FFFFFF;
		c.rounded(x + inset, y + inset, w - inset * 2, h - inset * 2, RADIUS * scale,
			Palette.mix(rest, selected ? 0x59B49DF5 : 0x26FFFFFF, hover));
	}

	private static void lock(
		Canvas c, float x, float y, float w, float h, float radius, float scale, boolean locked, boolean lit, boolean disabled
	) {
		if (disabled) {
			c.rounded(x, y, w, h, radius, PLATE_DISABLED);
			c.outline(x, y, w, h, radius, 0.5F, EDGE_DISABLED);
		} else {
			plate(c, x, y, w, h, radius, ease("lock", x, y, w, h, lit));
		}
		int color = disabled ? Palette.TEXT_MUTED : locked ? Palette.ACCENT : Palette.TEXT_SECONDARY;
		float middleX = x + w / 2;
		float middleY = y + h / 2;
		float shackle = locked ? 0 : 4 * scale;
		c.outline(middleX - 3 * scale + shackle, middleY - 5.5F * scale, 6 * scale, 8 * scale, 3 * scale, 1.2F * scale, color);
		c.rounded(middleX - 4.5F * scale, middleY - 1 * scale, 9 * scale, 7 * scale, 1.5F * scale, color);
	}

	static void toggle(float x, float middleY, boolean on, boolean active) {
		if (graphics == null) {
			return;
		}
		var pose = graphics.pose();
		float scale = pose.m00();
		float left = pose.m00() * x + pose.m20();
		float top = pose.m11() * (middleY - SWITCH_HEIGHT / 2) + pose.m21();
		float width = SWITCH_WIDTH * scale;
		float height = SWITCH_HEIGHT * scale;
		float state = ease("switch", left, top, width, height, on);
		Canvas c = Canvas.inGui(graphics);
		c.alpha(alpha * (active ? 1 : 0.45F));
		c.rounded(left, top, width, height, height / 2, Palette.mix(0xFF575070, Palette.ACCENT, state));
		float knob = height - 3 * scale;
		c.rounded(left + 1.5F * scale + (width - height) * state, top + 1.5F * scale, knob, knob, knob / 2,
			Palette.mix(Palette.TEXT_SECONDARY, Palette.ON_ACCENT, state));
	}

	/** What a world or server in a list lies on. */
	public static void card(GuiGraphicsExtractor onto, int x, int y, int w, int h, boolean lit) {
		var pose = onto.pose();
		Canvas c = Canvas.inGui(onto);
		float left = x + pose.m20();
		float top = y + pose.m21();
		c.rounded(left, top, w, h, RADIUS, lit ? 0xFF2C273B : 0xFF221E2E);
		c.outline(left, top, w, h, RADIUS, 0.5F, lit ? 0x66B49DF5 : 0x1FECEAF4);
	}

	/** The row of a list that is chosen or pointed at. */
	public static boolean selection(GuiGraphicsExtractor onto, int x, int y, int w, int h, boolean strong) {
		if (!ClientConfig.get().widgets) {
			return false;
		}
		var pose = onto.pose();
		Canvas c = Canvas.inGui(onto);
		float left = x + pose.m20();
		float top = y + pose.m21();
		c.rounded(left, top, w, h, RADIUS, strong ? 0x40B49DF5 : 0x2EB49DF5);
		c.outline(left, top, w, h, RADIUS, 0.5F, strong ? Palette.ACCENT : 0x80B49DF5);
		return true;
	}

	/** The lines above and below a list: one hairline each instead of two thick ones. In a panel its dark background goes too. */
	public static boolean separator(GuiGraphicsExtractor onto, Identifier texture, int x, int y, int w, int h) {
		if (Compact.cards() && texture.getPath().equals("textures/gui/menu_list_background.png")) {
			return true;
		}
		if (!ClientConfig.get().widgets || !texture.getNamespace().equals("minecraft")
			|| !texture.getPath().endsWith("header_separator.png") && !texture.getPath().endsWith("footer_separator.png")) {
			return false;
		}
		boolean above = texture.getPath().endsWith("header_separator.png");
		onto.fill(x, above ? y + h - 1 : y, x + w, above ? y + h : y + 1, 0x26ECEAF4);
		return true;
	}

	/** Whether the button or slider drawn last sits exactly here. */
	static boolean isPlate(int x, int y, int w, int h) {
		return graphics != null && x == plateX && y == plateY && w == plateWidth && h == plateHeight;
	}

	static boolean isSlider() {
		return slider;
	}

	private static void remember(int x, int y, int w, int h) {
		plateX = x;
		plateY = y;
		plateWidth = w;
		plateHeight = h;
		slider = false;
	}

	/** Goes to 0 or 1 over a few frames, or at once where nothing was drawn just before. */
	private static float ease(String what, float x, float y, float w, float h, boolean on) {
		long now = Util.getMillis();
		if (EASED.size() > 400) {
			EASED.values().removeIf(eased -> now - eased.seen > FORGET_AFTER);
		}
		float goal = on ? 1 : 0;
		Eased eased = EASED.computeIfAbsent(new Spot(what, x, y, w, h), spot -> new Eased());
		if (now - eased.seen > FORGET_AFTER) {
			eased.value = goal;
		} else {
			eased.value += (goal - eased.value) * (1 - (float) Math.exp(-(now - eased.seen) / 1000.0F * 18));
		}
		eased.seen = now;
		return eased.value;
	}
}
