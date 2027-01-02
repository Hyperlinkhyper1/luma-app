package cc.lumaapp.client.menu;

import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Palette;
import java.util.List;
import java.util.function.Consumer;
import net.minecraft.client.resources.language.I18n;
import org.jspecify.annotations.Nullable;

/** A question over a screen, which has to be answered first. Without {@code onNo} it only has the one button. */
record Question(String title, String message, String yes, Runnable onYes, @Nullable Runnable onNo) {
	/** What happens when it is waved away. */
	Runnable otherwise() {
		return onNo == null ? onYes : onNo;
	}

	/** Draws it over everything else. {@code answer} gets what the chosen button does. */
	void draw(Canvas c, Ui ui, Consumer<Runnable> answer) {
		ui.only();
		c.fill(0, 0, c.width + 1, c.height + 1, 0x99100D18);
		float w = 520;
		List<String> heading = c.wrap(Face.BOLD, 22, title, w - 56, 2);
		List<String> lines = c.wrap(Face.REGULAR, 16, message, w - 56, 8);
		float h = 118 + heading.size() * 28 + lines.size() * 23;
		float x = (c.width - w) / 2;
		float y = (c.height - h) / 2;
		c.rounded(x, y, w, h, 18, Palette.SURFACE);
		c.outline(x, y, w, h, 18, 1, Palette.BORDER);
		float at = y + 38;
		for (String line : heading) {
			c.text(Face.BOLD, 22, line, x + 28, at, Palette.TEXT);
			at += 28;
		}
		at += 2;
		for (String line : lines) {
			c.text(Face.REGULAR, 16, line, x + 28, at, Palette.TEXT_SECONDARY);
			at += 23;
		}
		float buttonY = y + h - 66;
		if (onNo == null) {
			ui.button("answer yes", yes, x + 24, buttonY, w - 48, 44, true, () -> answer.accept(onYes));
			return;
		}
		float half = (w - 60) / 2;
		ui.button("answer no", I18n.get("gui.cancel"), x + 24, buttonY, half, 44, false, () -> answer.accept(onNo));
		ui.button("answer yes", yes, x + 36 + half, buttonY, half, 44, true, () -> answer.accept(onYes));
	}
}
