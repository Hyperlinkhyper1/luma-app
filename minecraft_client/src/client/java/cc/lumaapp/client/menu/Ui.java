package cc.lumaapp.client.menu;

import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import com.mojang.blaze3d.platform.InputConstants;
import com.mojang.blaze3d.platform.cursor.CursorTypes;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import net.minecraft.client.Minecraft;
import net.minecraft.client.input.KeyEvent;
import net.minecraft.client.resources.sounds.SimpleSoundInstance;
import net.minecraft.sounds.SoundEvents;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/**
 * Buttons that exist for as long as they are drawn. Each frame the screen
 * draws itself and names the areas that do something; a click, Tab or Enter
 * then goes to whatever was drawn last.
 */
public final class Ui {
	private record Area(String id, String label, float x, float y, float w, float h, Runnable action) {
		boolean contains(float px, float py) {
			return px >= x && py >= y && px < x + w && py < y + h;
		}
	}

	private List<Area> areas = new ArrayList<>();
	private List<Area> drawing = new ArrayList<>();
	private final Map<String, Float> eased = new HashMap<>();
	private @Nullable String focused;
	private float mouseX;
	private float mouseY;
	private float seconds;
	private long last = Util.getMillis();
	public Canvas c;

	public void begin(Canvas canvas) {
		c = canvas;
		mouseX = canvas.mouseX();
		mouseY = canvas.mouseY();
		long now = Util.getMillis();
		seconds = Math.min(0.1F, (now - last) / 1000.0F);
		last = now;
		drawing = new ArrayList<>();
	}

	public void end() {
		areas = drawing;
		if (focused != null && areas.stream().noneMatch(area -> area.id.equals(focused))) {
			focused = null;
		}
	}

	public float seconds() {
		return seconds;
	}

	/** Moves towards {@code goal} from frame to frame, starting there the first time. */
	public float ease(String key, float goal, float speed) {
		float value = eased.getOrDefault(key, goal);
		value += (goal - value) * (1 - (float) Math.exp(-seconds * speed));
		eased.put(key, value);
		return value;
	}

	/** Makes an area clickable. Returns how strongly it is pointed at, 0 to 1. */
	public float area(String id, String label, float x, float y, float w, float h, Runnable action) {
		Area area = new Area(id, label, x, y, w, h, action);
		drawing.add(area);
		boolean hovered = area.contains(mouseX, mouseY);
		if (hovered) {
			c.graphics.requestCursor(CursorTypes.POINTING_HAND);
		}
		if (id.equals(focused)) {
			c.outline(x - 3, y - 3, w + 6, h + 6, 12, 2, Palette.ACCENT);
		}
		return ease("hover " + id, hovered || id.equals(focused) ? 1 : 0, 18);
	}

	public boolean hovering(float x, float y, float w, float h) {
		return mouseX >= x && mouseY >= y && mouseX < x + w && mouseY < y + h;
	}

	public void iconButton(String id, Icon icon, String label, float centerX, float centerY, Runnable action) {
		iconButton(id, icon, label, centerX, centerY, 42, 24, true, action);
	}

	public void iconButton(
		String id, Icon icon, String label, float centerX, float centerY, float side, float size, boolean tipBelow, Runnable action
	) {
		float hover = area(id, label, centerX - side / 2, centerY - side / 2, side, side, action);
		c.rounded(centerX - side / 2, centerY - side / 2, side, side, 10, Palette.fade(0x30FFFFFF, hover));
		c.icon(icon, centerX, centerY, size, Palette.mix(Palette.TEXT_SECONDARY, Palette.TEXT, hover));
		if (hover > 0.02F) {
			tip(label, centerX, tipBelow ? centerY + side / 2 + 20 : centerY - side / 2 - 20, hover);
		}
	}

	private void tip(String label, float centerX, float middleY, float strength) {
		float width = c.textWidth(Face.MEDIUM, 15, label) + 20;
		float x = Math.clamp(centerX - width / 2, 8, Math.max(8, c.width - width - 8));
		c.rounded(x, middleY - 14, width, 28, 8, Palette.fade(0xF0272232, strength));
		c.text(Face.MEDIUM, 15, label, x + 10, middleY, Palette.fade(Palette.TEXT, strength));
	}

	public void button(String id, String label, float x, float y, float w, float h, boolean primary, Runnable action) {
		float hover = area(id, label, x, y, w, h, action);
		if (primary) {
			c.rounded(x, y, w, h, 12, Palette.mix(Palette.ACCENT, Palette.ACCENT_HOVER, hover));
		} else {
			c.rounded(x, y, w, h, 12, Palette.mix(0x1FFFFFFF, 0x38FFFFFF, hover));
		}
		c.centered(Face.MEDIUM, 17, c.fit(Face.MEDIUM, 17, label, w - 20), x + w / 2, y + h / 2,
			primary ? Palette.ON_ACCENT : Palette.TEXT);
	}

	/** A row with a label and a switch. */
	public void toggle(String id, Icon icon, String label, float x, float y, float w, boolean on, Runnable action) {
		float height = 50;
		float hover = area(id, label, x, y, w, height, action);
		float state = ease("on " + id, on ? 1 : 0, 18);
		c.rounded(x, y, w, height, 12, Palette.mix(0x12FFFFFF, 0x26FFFFFF, hover));
		c.icon(icon, x + 26, y + height / 2, 22, Palette.mix(Palette.TEXT_MUTED, Palette.ACCENT, state));
		c.text(Face.MEDIUM, 17, c.fit(Face.MEDIUM, 17, label, w - 120), x + 50, y + height / 2, Palette.TEXT);
		float trackX = x + w - 60;
		float trackY = y + height / 2 - 12;
		c.rounded(trackX, trackY, 44, 24, 12, Palette.mix(0xFF575070, Palette.ACCENT, state));
		c.rounded(trackX + 3 + 20 * state, trackY + 3, 18, 18, 9, Palette.mix(Palette.TEXT_SECONDARY, Palette.ON_ACCENT, state));
	}

	/** The middle of an area in window pixels; for the client's own checks. */
	public float[] middleOf(String id) {
		for (Area area : areas) {
			if (area.id.equals(id)) {
				return new float[] {c.toPixels(area.x + area.w / 2), c.toPixels(area.y + area.h / 2)};
			}
		}
		throw new IllegalArgumentException("Nothing on screen is called " + id);
	}

	public boolean click(float x, float y) {
		for (int i = areas.size() - 1; i >= 0; i--) {
			if (areas.get(i).contains(x, y)) {
				focused = null;
				press(areas.get(i));
				return true;
			}
		}
		return false;
	}

	private void press(Area area) {
		Minecraft.getInstance().getSoundManager().play(SimpleSoundInstance.forUI(SoundEvents.UI_BUTTON_CLICK));
		area.action.run();
	}

	public boolean key(KeyEvent event) {
		if (event.key() == InputConstants.KEY_TAB && !areas.isEmpty()) {
			int at = -1;
			for (int i = 0; i < areas.size(); i++) {
				if (areas.get(i).id.equals(focused)) {
					at = i;
				}
			}
			int next = event.hasShiftDown() ? (at <= 0 ? areas.size() - 1 : at - 1) : (at + 1) % areas.size();
			focused = areas.get(next).id;
			Minecraft.getInstance().getNarrator().saySystemNow(areas.get(next).label);
			return true;
		}
		boolean confirms = event.key() == InputConstants.KEY_RETURN
			|| event.key() == InputConstants.KEY_NUMPADENTER || event.key() == InputConstants.KEY_SPACE;
		if (confirms && focused != null) {
			for (Area area : areas) {
				if (area.id.equals(focused)) {
					press(area);
					return true;
				}
			}
		}
		return false;
	}
}
