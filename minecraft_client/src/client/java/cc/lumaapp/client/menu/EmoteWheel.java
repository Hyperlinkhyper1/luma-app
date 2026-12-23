package cc.lumaapp.client.menu;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.mc.Game;
import cc.lumaapp.client.mc.OwnScreen;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Palette;
import cc.lumaapp.client.wardrobe.Emote;
import cc.lumaapp.client.wardrobe.Emotes;
import cc.lumaapp.client.wardrobe.Wardrobe;
import com.mojang.blaze3d.platform.InputConstants;
import net.minecraft.client.KeyMapping;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.input.KeyEvent;
import net.minecraft.client.input.MouseButtonEvent;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.network.chat.Component;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/**
 * The emotes around the middle of the screen. Pointing in the direction of one
 * is enough. Hold the key, point and let go, or press it once and click.
 */
public final class EmoteWheel extends OwnScreen {
	private static final float TILE_WIDTH = 132;
	private static final float TILE_HEIGHT = 144;
	private static final float PICTURE = 118;
	/** Around the middle nothing is chosen. */
	private static final float NEUTRAL = 70;
	private static final long A_TAP = 300;

	private final KeyMapping key;
	private final @Nullable Emote[] emotes = Wardrobe.wheel();
	private final Ui ui = new Ui();
	private final long openedAt = Util.getMillis();
	/** The key that opened this was let go, so pressing it again means something. */
	private boolean letGo;
	/** The mouse was moved since it opened. Until then it only happens to be somewhere. */
	private boolean pointed;
	private float @Nullable [] startedAt;

	public EmoteWheel(KeyMapping key) {
		super(Component.translatable("luma_client.emotes.title"));
		this.key = key;
		this.letGo = !key.isDown();
	}

	@Override
	public boolean isPauseScreen() {
		return false;
	}

	@Override
	protected void draw(GuiGraphicsExtractor graphics) {
		Canvas c = new Canvas(graphics);
		ui.begin(c);
		float open = ui.ease("open", 1, 16);
		c.alpha(open);
		c.fill(0, 0, c.width + 1, c.height + 1, 0x73100D18);
		if (startedAt == null) {
			startedAt = new float[] {c.mouseX(), c.mouseY()};
		} else if (Math.hypot(c.mouseX() - startedAt[0], c.mouseY() - startedAt[1]) > 4) {
			pointed = true;
		}
		int chosen = chosen(c);
		for (int i = 0; i < emotes.length; i++) {
			tile(c, i, i == chosen, open);
		}
		Emote emote = chosen < 0 ? null : emotes[chosen];
		String name = emote == null ? title.getString() : emote.name();
		String hint = I18n.get("luma_client.emotes.hint");
		float w = Math.max(c.textWidth(Face.BOLD, 26, name), c.textWidth(Face.REGULAR, 15, hint)) + 48;
		c.rounded((c.width - w) / 2, c.height / 2 - 40, w, 80, 20, 0xF217141F);
		c.outline((c.width - w) / 2, c.height / 2 - 40, w, 80, 20, 1, 0x26ECEAF4);
		c.centered(Face.BOLD, 26, name, c.width / 2, c.height / 2 - 11, Palette.TEXT);
		c.centered(Face.REGULAR, 15, hint, c.width / 2, c.height / 2 + 17, Palette.TEXT_SECONDARY);
		c.alpha(1);
		ui.end();
	}

	private void tile(Canvas c, int index, boolean chosen, float open) {
		Emote emote = emotes[index];
		float[] middle = middleOf(c, index);
		float grown = ui.ease("chosen " + index, chosen && emote != null ? 1 : 0, 18);
		float scale = (0.9F + 0.1F * open) * (1 + 0.08F * grown);
		float w = TILE_WIDTH * scale;
		float h = TILE_HEIGHT * scale;
		float x = middle[0] - w / 2;
		float y = middle[1] - h / 2;
		c.rounded(x, y, w, h, 18, Palette.mix(emote == null ? 0x8017141F : 0xE617141F, 0xF22E2742, grown));
		c.outline(x, y, w, h, 18, 1 + grown, Palette.mix(0x26ECEAF4, Palette.ACCENT, grown));
		String number = String.valueOf(index + 1);
		c.text(Face.MEDIUM, 14, number, x + 12, y + 17, Palette.mix(Palette.TEXT_MUTED, Palette.ACCENT, grown));
		if (emote == null) {
			c.centered(Face.REGULAR, 14, I18n.get("luma_client.emotes.empty"), middle[0], middle[1], Palette.TEXT_MUTED);
			return;
		}
		float picture = PICTURE * scale;
		c.image(LumaClient.id("textures/emotes/" + emote.id + ".png"), middle[0] - picture / 2, y + 2 * scale, picture, picture,
			0, 0, 1, 1, true);
		c.centered(Face.MEDIUM, 16, c.fit(Face.MEDIUM, 16, emote.name(), w - 16), middle[0], y + h - 21 * scale,
			Palette.mix(Palette.TEXT_SECONDARY, Palette.TEXT, grown));
	}

	/** Clockwise from the top, a little wider than high so the names have room. */
	private float[] middleOf(Canvas c, int index) {
		double angle = 2 * Math.PI * index / emotes.length;
		float high = Math.min(320, c.height / 2 - TILE_HEIGHT * 0.54F - 12);
		float wide = Math.min(high * 1.25F, c.width / 2 - TILE_WIDTH * 0.54F - 12);
		return new float[] {c.width / 2 + (float) Math.sin(angle) * wide, c.height / 2 - (float) Math.cos(angle) * high};
	}

	/** The place the mouse points towards, or -1. */
	private int chosen(Canvas c) {
		float x = c.mouseX() - c.width / 2;
		float y = c.mouseY() - c.height / 2;
		if (!pointed || Math.hypot(x, y) < NEUTRAL) {
			return -1;
		}
		int nearest = -1;
		double best = Double.MAX_VALUE;
		for (int i = 0; i < emotes.length; i++) {
			float[] middle = middleOf(c, i);
			double away = Math.hypot(c.mouseX() - middle[0], c.mouseY() - middle[1]);
			if (away < best) {
				best = away;
				nearest = i;
			}
		}
		return nearest;
	}

	/** Where a place is, in the game's own GUI units. */
	public float[] placeOf(int index) {
		float[] middle = middleOf(ui.c, index);
		return new float[] {ui.c.guiExact(middle[0]), ui.c.guiExact(middle[1])};
	}

	private boolean play(int index) {
		Emote emote = index < 0 ? null : emotes[index];
		if (emote == null) {
			return false;
		}
		onClose();
		Emotes.play(emote);
		return true;
	}

	@Override
	public boolean mouseClicked(MouseButtonEvent event, boolean doubleClick) {
		if (ui.c == null || !Game.isLeft(event.button())) {
			return false;
		}
		pointed = true;
		if (play(chosen(ui.c))) {
			Game.clickSound();
		}
		return true;
	}

	@Override
	public boolean keyPressed(KeyEvent event) {
		int number = event.key() - InputConstants.KEY_1;
		if (number >= 0 && number < emotes.length) {
			play(number);
			return true;
		}
		if (letGo && key.matches(event)) {
			onClose();
			return true;
		}
		return super.keyPressed(event);
	}

	@Override
	public boolean keyReleased(KeyEvent event) {
		if (!key.matches(event)) {
			return super.keyReleased(event);
		}
		if (!letGo && Util.getMillis() - openedAt > A_TAP && ui.c != null && !play(chosen(ui.c))) {
			onClose();
		}
		letGo = true;
		return true;
	}
}
