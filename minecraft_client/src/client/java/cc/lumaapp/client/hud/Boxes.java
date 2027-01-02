package cc.lumaapp.client.hud;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Palette;

/**
 * What every part of the overlay is built from: flat dark boxes on the pixel grid of the game's font, each
 * missing the one pixel in its outer corners. A part is a square with an icon and the value next to it.
 */
final class Boxes {
	/** The height of a line, and both sides of the square with its icon. */
	static final int LINE = 13;
	static final int GAP = 1;
	/** Between the edge of a box and the text in it. */
	static final int PADDING = 5;
	static final int SEGMENT = 3;

	private Boxes() {
	}

	static int background() {
		return Palette.fade(0xFF000000, ClientConfig.get().hudBackground);
	}

	static void box(Canvas c, float x, float y, float w, float h, int color) {
		box(c, x, y, w, h, color, true, true, true, true);
	}

	/** The square in front of a value; only its left corners are cut. */
	static void left(Canvas c, float x, float y, float w, float h, int color) {
		box(c, x, y, w, h, color, true, true, false, false);
	}

	static void right(Canvas c, float x, float y, float w, float h, int color) {
		box(c, x, y, w, h, color, false, false, true, true);
	}

	/** Corners that touch the edge of the screen are never cut. */
	static void box(
		Canvas c, float x, float y, float w, float h, int color,
		boolean topLeft, boolean bottomLeft, boolean topRight, boolean bottomRight
	) {
		boolean clearLeft = x > 0.5F;
		boolean clearRight = x + w < c.width - 1;
		boolean clearTop = y > 0.5F;
		boolean clearBottom = y + h < c.height - 1;
		row(c, x, y, w, color, topLeft && clearLeft && clearTop, topRight && clearRight && clearTop);
		c.fill(x, y + 1, w, h - 2, color);
		row(c, x, y + h - 1, w, color, bottomLeft && clearLeft && clearBottom, bottomRight && clearRight && clearBottom);
	}

	private static void row(Canvas c, float x, float y, float w, int color, boolean cutLeft, boolean cutRight) {
		float from = cutLeft ? x + 1 : x;
		c.fill(from, y, (cutRight ? x + w - 1 : x + w) - from, 1, color);
	}

	/** A bar of small blocks, of which a share is lit. */
	static void segments(Canvas c, float x, float y, int count, int height, float share, int color) {
		int lit = share <= 0 ? 0 : Math.clamp((int) Math.ceil(share * count), 1, count);
		for (int i = 0; i < count; i++) {
			c.fill(x + i * (SEGMENT + 1), y, SEGMENT, height, i < lit ? color : 0x80000000);
		}
	}

	static int segmentsWidth(int count) {
		return count * (SEGMENT + 1) - 1;
	}
}
