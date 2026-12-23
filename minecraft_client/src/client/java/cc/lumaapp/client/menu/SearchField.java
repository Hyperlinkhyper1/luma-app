package cc.lumaapp.client.menu;

import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.components.EditBox;
import net.minecraft.network.chat.Component;
import net.minecraft.util.Util;

/** A search field in luma's style. The game's own text box does the typing, so every keyboard works. */
final class SearchField {
	private static final float SIZE = 16;
	final EditBox box;
	private final Component hint;

	SearchField(Component hint) {
		this.hint = hint;
		box = new EditBox(Minecraft.getInstance().font, 0, 0, 200, 15, hint);
		box.setMaxLength(60);
	}

	String query() {
		return box.getValue().strip().toLowerCase(java.util.Locale.ROOT);
	}

	boolean isEmpty() {
		return box.getValue().isEmpty();
	}

	void clear() {
		box.setValue("");
	}

	void draw(Ui ui, float x, float y, float w, float h) {
		Canvas c = ui.c;
		// Where the system puts its own window for typing Chinese and the like.
		box.setX(c.gui(x + 40));
		box.setY(c.gui(y + h / 2 - 8));
		float middle = y + h / 2;
		c.rounded(x, y, w, h, 12, 0x66100D18);
		c.outline(x, y, w, h, 12, 1, box.isFocused() ? 0x66B49DF5 : 0x26ECEAF4);
		c.icon(Icon.SEARCH, x + 22, middle, 20, Palette.TEXT_MUTED);
		String text = box.getValue();
		float left = x + 42;
		float room = w - 42 - (text.isEmpty() ? 14 : 44);
		if (text.isEmpty()) {
			c.text(Face.REGULAR, SIZE, c.fit(Face.REGULAR, SIZE, hint.getString(), room), left, middle, Palette.TEXT_MUTED);
		} else {
			ui.iconButton("clear search", Icon.CLOSE, net.minecraft.client.resources.language.I18n.get("luma_client.options.clear"),
				x + w - 22, middle, 30, 18, true, this::clear);
		}
		int cursor = box.getCursorPosition();
		float caret = c.textWidth(Face.REGULAR, SIZE, text.substring(0, cursor));
		float shift = Math.max(0, caret - room + 2);
		ui.clip(left, y, room + 2, h, () -> {
			if (!box.getHighlighted().isEmpty()) {
				float a = c.textWidth(Face.REGULAR, SIZE, text.substring(0, Math.min(cursor, box.highlightPos)));
				float b = c.textWidth(Face.REGULAR, SIZE, text.substring(0, Math.max(cursor, box.highlightPos)));
				c.fill(left + a - shift, middle - 11, b - a, 22, 0x66B49DF5);
			}
			c.text(Face.REGULAR, SIZE, text, left - shift, middle, Palette.TEXT);
			if (box.isFocused() && Util.getMillis() / 500 % 2 == 0) {
				c.fill(left + caret - shift - (text.isEmpty() ? 3 : 0), middle - 10, 1.5F, 20, Palette.ACCENT);
			}
		});
	}
}
