package cc.lumaapp.client.menu;

import cc.lumaapp.client.mc.Game;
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
import java.util.function.DoubleConsumer;
import java.util.function.IntConsumer;
import net.minecraft.client.Minecraft;
import net.minecraft.client.input.KeyEvent;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/**
 * Buttons that exist for as long as they are drawn. Each frame the screen
 * draws itself and names the areas that do something; a click, Tab or Enter
 * then goes to whatever was drawn last.
 */
public final class Ui {
	private record Area(
		String id, String label, float x, float y, float w, float h, Runnable action, @Nullable IntConsumer nudge
	) {
		boolean contains(float px, float py) {
			return px >= x && py >= y && px < x + w && py < y + h;
		}
	}

	private List<Area> areas = new ArrayList<>();
	private List<Area> drawing = new ArrayList<>();
	private final List<Runnable> tips = new ArrayList<>();
	private final Map<String, Float> eased = new HashMap<>();
	private @Nullable String focused;
	private float mouseX;
	private float mouseY;
	private float seconds;
	private float @Nullable [] bounds;
	private @Nullable String held;
	private @Nullable Runnable letGo;
	private boolean byMouse;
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
		tips.clear();
	}

	/** Draws the tips, which wait until now so that no panel covers them. */
	public void end() {
		tips.forEach(Runnable::run);
		tips.clear();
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

	/** Draws content cut off at the edges of an area; what falls outside can't be pointed at either. */
	public void clip(float x, float y, float w, float h, Runnable content) {
		float[] before = bounds;
		bounds = new float[] {x, y, x + w, y + h};
		c.clip(x, y, w, h, content);
		bounds = before;
	}

	/** Draws something that can't be used now. */
	public void shut(Runnable content) {
		float[] before = bounds;
		bounds = new float[4];
		content.run();
		bounds = before;
	}

	/** Forgets every area so far, for a question that has to be answered first. */
	public void only() {
		drawing.clear();
		tips.clear();
	}

	/** Makes an area clickable. Returns how strongly it is pointed at, 0 to 1. */
	public float area(String id, String label, float x, float y, float w, float h, Runnable action) {
		return area(id, label, x, y, w, h, action, null);
	}

	/** An area that also takes the left and right arrow keys, as -1 and 1. */
	public float area(
		String id, String label, float x, float y, float w, float h, Runnable action, @Nullable IntConsumer nudge
	) {
		Area area = new Area(id, label, x, y, w, h, action, nudge);
		if (bounds != null) {
			float left = Math.max(x, bounds[0]);
			float top = Math.max(y, bounds[1]);
			float right = Math.min(x + w, bounds[2]);
			float bottom = Math.min(y + h, bounds[3]);
			if (right <= left || bottom <= top) {
				return 0;
			}
			area = new Area(id, label, left, top, right - left, bottom - top, action, nudge);
		}
		drawing.add(area);
		boolean hovered = held == null ? area.contains(mouseX, mouseY) : id.equals(held);
		if (hovered) {
			c.graphics.requestCursor(CursorTypes.POINTING_HAND);
		}
		if (id.equals(focused)) {
			c.outline(x - 3, y - 3, w + 6, h + 6, 12, 2, Palette.ACCENT);
		}
		return ease("hover " + id, hovered || id.equals(focused) ? 1 : 0, 18);
	}

	public boolean hovering(float x, float y, float w, float h) {
		if (bounds != null && (mouseX < bounds[0] || mouseY < bounds[1] || mouseX >= bounds[2] || mouseY >= bounds[3])) {
			return false;
		}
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
		tip(label, centerX, tipBelow ? centerY + side / 2 + 20 : centerY - side / 2 - 20, hover);
	}

	/** Shows a tip over everything else, as strongly as its button is pointed at. */
	public void tip(String label, float centerX, float middleY, float strength) {
		if (strength > 0.02F) {
			tips.add(() -> drawTip(label, centerX, middleY, strength));
		}
	}

	private void drawTip(String label, float centerX, float middleY, float strength) {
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
		knob(x + w - 60, y + height / 2, state);
	}

	private void knob(float x, float middleY, float state) {
		c.rounded(x, middleY - 12, 44, 24, 12, Palette.mix(0xFF575070, Palette.ACCENT, state));
		c.rounded(x + 3 + 20 * state, middleY - 9, 18, 18, 9, Palette.mix(Palette.TEXT_SECONDARY, Palette.ON_ACCENT, state));
	}

	/** Only the switch of a row, 44 wide, for a row that is clickable by itself. */
	public void knob(String id, float x, float middleY, boolean on) {
		knob(x, middleY, ease("on " + id, on ? 1 : 0, 18));
	}

	/**
	 * A track with a handle. {@code moved} hears where it is, 0 to 1, for as long
	 * as it is dragged, and {@code done} that it was let go.
	 */
	public void slider(
		String id, String label, float x, float middleY, float w, double value, DoubleConsumer moved, Runnable done, IntConsumer nudge
	) {
		float hover = area(id, label, x - 9, middleY - 17, w + 18, 34, () -> hold(id, done), nudge);
		if (id.equals(held)) {
			moved.accept(Math.clamp((mouseX - x) / w, 0, 1));
		}
		float at = x + w * (float) Math.clamp(value, 0, 1);
		c.rounded(x, middleY - 3, w, 6, 3, 0x33FFFFFF);
		if (at > x + 3) {
			c.rounded(x, middleY - 3, at - x, 6, 3, Palette.ACCENT);
		}
		float radius = 8 + 2 * hover;
		c.rounded(at - radius, middleY - radius, radius * 2, radius * 2, radius, Palette.mix(Palette.ACCENT, Palette.ACCENT_HOVER, hover));
	}

	/** A value with an arrow on each side to go through the others. */
	public void choice(String id, String label, String value, float x, float middleY, float w, IntConsumer step) {
		float h = 38;
		float y = middleY - h / 2;
		c.rounded(x, y, w, h, 10, 0x1FFFFFFF);
		float middle = area(id, label, x + 38, y, w - 76, h, () -> step.accept(1), step);
		float back = area(id + " back", label, x, y, 38, h, () -> step.accept(-1));
		float next = area(id + " next", label, x + w - 38, y, 38, h, () -> step.accept(1));
		c.rounded(x, y, 38, h, 10, Palette.fade(0x30FFFFFF, back));
		c.rounded(x + w - 38, y, 38, h, 10, Palette.fade(0x30FFFFFF, next));
		c.icon(Icon.CHEVRON_LEFT, x + 19, middleY, 22, Palette.mix(Palette.TEXT_SECONDARY, Palette.TEXT, back));
		c.icon(Icon.CHEVRON, x + w - 19, middleY, 22, Palette.mix(Palette.TEXT_SECONDARY, Palette.TEXT, next));
		c.centered(Face.MEDIUM, 16, c.fit(Face.MEDIUM, 16, value, w - 84), x + w / 2, middleY,
			Palette.mix(Palette.TEXT, Palette.ACCENT_HOVER, middle));
	}

	/** Keeps the mouse on something until the button is let go. Only for a press of the mouse. */
	public void hold(String id, Runnable whenLetGo) {
		if (byMouse) {
			held = id;
			letGo = whenLetGo;
		}
	}

	public boolean holding(String id) {
		return id.equals(held);
	}

	/** Whether the action that runs now comes from the mouse and not from a key. */
	public boolean byMouse() {
		return byMouse;
	}

	public float mouseX() {
		return mouseX;
	}

	public float mouseY() {
		return mouseY;
	}

	public boolean isFocused(String id) {
		return id.equals(focused);
	}

	/** The mouse button went up. */
	public void release() {
		Runnable done = letGo;
		held = null;
		letGo = null;
		if (done != null) {
			done.run();
		}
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
				byMouse = true;
				press(areas.get(i));
				byMouse = false;
				return true;
			}
		}
		return false;
	}

	private void press(Area area) {
		Game.clickSound();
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
		boolean left = event.key() == InputConstants.KEY_LEFT;
		if (focused != null && (left || event.key() == InputConstants.KEY_RIGHT)) {
			for (Area area : areas) {
				if (area.id.equals(focused) && area.nudge != null) {
					area.nudge.accept(left ? -1 : 1);
					return true;
				}
			}
		}
		return false;
	}
}
