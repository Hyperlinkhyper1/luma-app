package cc.lumaapp.client.studio;

import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Palette;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/** One line at the bottom: how far a capture is, or how to fly in the studio. */
public final class StudioHud {
	private static final long HINT = 6000;
	private static long flyingSince;

	private StudioHud() {
	}

	public static void draw(GuiGraphicsExtractor graphics) {
		String line = Studio.isOpen() ? hint() : Capturer.status();
		if (line == null) {
			return;
		}
		Canvas c = new Canvas(graphics);
		float w = c.textWidth(Face.MEDIUM, 17, line) + 40;
		float x = (c.width - w) / 2;
		float y = c.height - 170;
		c.rounded(x, y, w, 42, 14, 0xE617141F);
		c.centered(Face.MEDIUM, 17, line, c.width / 2, y + 21, Palette.TEXT);
	}

	private static @Nullable String hint() {
		Minecraft minecraft = Minecraft.getInstance();
		long now = Util.getMillis();
		if (minecraft.gui.screen() != null) {
			flyingSince = 0;
			return null;
		}
		if (flyingSince == 0) {
			flyingSince = now;
		}
		return now - flyingSince < HINT ? I18n.get("luma_client.studio.flying") : null;
	}
}
