package cc.lumaapp.client.menu;

import cc.lumaapp.client.ui.Palette;

/** How far a list is scrolled, with a bar that can be dragged. */
final class Scroller {
	private final String id;
	private float goal;
	private float room;
	private float grabbed;

	Scroller(String id) {
		this.id = id;
	}

	void top() {
		goal = 0;
	}

	void by(float amount) {
		goal = Math.clamp(goal + amount, 0, room);
	}

	/** Brings the part from {@code top} to {@code bottom} of a list {@code height} high into view. */
	void show(float top, float bottom, float height) {
		goal = Math.max(0, Math.clamp(goal, bottom - height, Math.max(bottom - height, top)));
	}

	/** Draws the bar and returns how far down the list is this frame. */
	float draw(Ui ui, float x, float y, float height, float content) {
		room = Math.max(0, content - height);
		goal = Math.clamp(goal, 0, room);
		float at = Math.clamp(ui.ease(id + " scroll", goal, 20), 0, room);
		if (room > 0) {
			float thumb = Math.max(40, height * height / content);
			float thumbY = y + (height - thumb) * at / room;
			float hover = ui.area(id + " bar", "", x - 5, thumbY, 15, thumb, () -> {
				grabbed = ui.mouseY() - thumbY;
				ui.hold(id + " bar", () -> { });
			});
			if (ui.holding(id + " bar")) {
				goal = Math.clamp((ui.mouseY() - grabbed - y) / Math.max(1, height - thumb), 0, 1) * room;
			}
			ui.c.rounded(x, thumbY, 5, thumb, 2.5F, Palette.mix(0x40FFFFFF, 0xA0FFFFFF, hover));
		}
		return at;
	}
}
