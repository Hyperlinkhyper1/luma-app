package cc.lumaapp.client.menu;

import cc.lumaapp.client.scene.Look;
import cc.lumaapp.client.scene.Season;
import cc.lumaapp.client.scene.Weather;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Palette;
import net.minecraft.client.Minecraft;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/** luma's night sky: the crescent from its logo, stars, the weather, and what the season has in the air. */
final class Night {
	private static final int STARS = 150;
	private static final int FLAKES = 130;
	private static final int PETALS = 70;
	private static final int LEAVES = 54;
	private static final int FIREFLIES = 34;
	private static final int CLOUDS = 14;
	private static final int DROPS = 230;
	private static final int SPLASHES = 70;
	private static final int BOLT_STEPS = 18;
	/** Lightning strikes once in this many seconds, at a moment that differs each time. */
	private static final float STRIKE_EVERY = 9;
	private static final int[] SNOW_COLORS = {0xFFF0EEFF};
	private static final int[] PETAL_COLORS = {0xFFFFC9E0, 0xFFF7A8CB};
	private static final int[] LEAF_COLORS = {0xFFE8872B, 0xFFC9502B, 0xFFEBB53C};

	private Night() {
	}

	private static float spread(int seed) {
		int h = seed * 0x9E3779B1;
		h ^= h >>> 15;
		h *= 0x85EBCA77;
		h ^= h >>> 13;
		return (h >>> 1) / (float) Integer.MAX_VALUE;
	}

	/** {@code moon} is where it stands: 0..1 from the top left, or null when it is out of view. */
	static void sky(Canvas c, Look look, float @Nullable [] moon, float driftX, float driftY) {
		float horizon = c.height * 0.62F;
		c.gradient(0, 0, c.width, horizon, look.zenith(), look.night());
		c.fill(0, horizon, c.width, c.height - horizon + 1, look.night());
		double time = Util.getMillis() / 1000.0;
		float clear = 1 - look.weather().cover;
		float[] stars = new float[STARS * 4];
		for (int i = 0; i < STARS; i++) {
			float height = spread(i * 3 + 2);
			stars[i * 4] = spread(i * 3 + 1) * (c.width + 60) - 30 + driftX * 0.3F;
			stars[i * 4 + 1] = height * c.height * 0.5F + driftY * 0.3F;
			stars[i * 4 + 2] = i % 9 == 0 ? 4 : 2.4F;
			float twinkle = 0.65F + 0.35F * (float) Math.sin(time * (0.6 + spread(i + 900)) + i);
			stars[i * 4 + 3] = twinkle * (1 - height * 0.8F) * clear;
		}
		c.squares(stars, 0xFFE8E0FF);
		if (moon != null) {
			c.glow(moon[0] * c.width, moon[1] * c.height, 260, Palette.fade(0x4CB49DF5, 0.4F + 0.6F * clear));
			if (clear == 1) {
				c.crescent(moon[0] * c.width, moon[1] * c.height, 52, 0xFFE8E0FF);
			}
		}
		if (clear < 1) {
			clouds(c, look, time, driftX, driftY);
		}
		if (look.weather() == Weather.STORM) {
			lightning(c, time);
		}
	}

	private static void clouds(Canvas c, Look look, double time, float driftX, float driftY) {
		int light = Palette.mix(look.night(), 0xFFB9BEDA, 0.22F);
		int dark = Palette.mix(look.zenith(), 0xFF000000, 0.35F);
		for (int i = 0; i < CLOUDS; i++) {
			float size = 190 + 190 * spread(i * 7 + 41);
			double across = spread(i * 7 + 42) * (c.width + size * 2) + time * (5 + 7 * spread(i * 7 + 43));
			float x = (float) (across % (c.width + size * 2)) - size + driftX;
			float y = c.height * 0.36F * spread(i * 7 + 44) + driftY;
			c.glow(x, y, size, Palette.fade(i % 3 == 0 ? light : dark, 0.75F * look.weather().cover));
		}
	}

	/** How long ago lightning last struck, in seconds; below zero before the strike of this round. */
	private static float sinceStrike(double time) {
		long round = (long) (time / STRIKE_EVERY);
		return (float) (time - round * (double) STRIKE_EVERY) - 1 - (STRIKE_EVERY - 3) * spread((int) round * 3 + 71);
	}

	/** One soft flash that fades, never a flicker, and none at all when the game's own option hides them. */
	private static float flash(double time) {
		float since = sinceStrike(time);
		if (since < 0 || Minecraft.getInstance().options.hideLightningFlash().get()) {
			return 0;
		}
		return Math.min(1, since / 0.06F) * (float) Math.exp(-since * 4.5);
	}

	private static void lightning(Canvas c, double time) {
		c.gradient(0, 0, c.width, c.height * 0.62F, Palette.fade(0x80A9B4F0, flash(time)), Palette.fade(0xB0C4CCFF, flash(time)));
		float since = sinceStrike(time);
		if (since < 0 || since > 0.7F) {
			return;
		}
		int seed = (int) (long) (time / STRIKE_EVERY) * 101;
		float step = c.height * 0.4F / BOLT_STEPS;
		float x = c.width * (0.25F + 0.5F * spread(seed + 5));
		float[] bolt = new float[BOLT_STEPS * 10];
		float strength = 1 - since / 0.7F;
		for (int i = 0; i < BOLT_STEPS; i++) {
			float next = x + (spread(seed + 11 + i) - 0.5F) * step * 2.6F;
			float[] parts = {x, i * step, 5, step + 5, strength, Math.min(x, next), (i + 1) * step, Math.abs(next - x) + 5, 5, strength};
			System.arraycopy(parts, 0, bolt, i * 10, 10);
			x = next;
		}
		c.bars(bolt, 0xFFF2F0FF, 0xFFF2F0FF);
	}

	/** Everything in front of the village: the weather, or else what belongs to the season. */
	static void air(Canvas c, Look look, float driftX, float driftY) {
		switch (look.weather()) {
			case SEASON -> ofSeason(c, look.season(), driftX, driftY);
			case CLEAR -> {
			}
			case RAIN -> rain(c, 1, driftX, driftY);
			case STORM -> {
				rain(c, 1.6F, driftX, driftY);
				c.fill(0, 0, c.width + 1, c.height + 1, Palette.fade(0x33DDE2FF, flash(Util.getMillis() / 1000.0)));
			}
			case SNOW -> falling(c, FLAKES * 2, SNOW_COLORS, 2, 6, 84, 34, 18, driftX, driftY);
			case FOG -> mist(c, look, driftX, driftY);
		}
	}

	private static void ofSeason(Canvas c, Season season, float driftX, float driftY) {
		switch (season) {
			case WINTER -> falling(c, FLAKES, SNOW_COLORS, 2, 4, 52, 16, 14, driftX, driftY);
			case SPRING -> falling(c, PETALS, PETAL_COLORS, 3, 5, 30, 22, 34, driftX, driftY);
			case SUMMER -> fireflies(c, driftX, driftY);
			case AUTUMN -> falling(c, LEAVES, LEAF_COLORS, 4, 7, 42, 26, 46, driftX, driftY);
		}
	}

	/** Squares that come down and start again at the top: {@code fall} and {@code wind} are how far they get in a second. */
	private static void falling(
		Canvas c, int count, int[] colors, float smallest, float larger, float fall, float wind, float swing, float driftX, float driftY
	) {
		double time = Util.getMillis() / 1000.0;
		for (int color = 0; color < colors.length; color++) {
			float[] squares = new float[(count - color + colors.length - 1) / colors.length * 4];
			for (int at = 0; at < squares.length; at += 4) {
				int i = at / 4 * colors.length + color;
				float near = 0.35F + 0.65F * spread(i * 5 + 11);
				double sway = Math.sin(time * 0.7 + i) * swing * near;
				double x = spread(i * 5 + 12) * c.width + time * wind * near + sway + driftX * near * 1.6;
				double y = spread(i * 5 + 13) * c.height + time * fall * near + driftY * near * 1.6;
				squares[at] = (float) Math.floorMod((long) (x * 16), (long) (c.width * 16)) / 16;
				squares[at + 1] = (float) Math.floorMod((long) (y * 16), (long) (c.height * 16)) / 16;
				squares[at + 2] = smallest + larger * near;
				squares[at + 3] = 0.18F + 0.5F * near;
			}
			c.squares(squares, colors[color]);
		}
	}

	private static void rain(Canvas c, float heavy, float driftX, float driftY) {
		double time = Util.getMillis() / 1000.0;
		float[] drops = new float[Math.round(DROPS * heavy) * 5];
		for (int at = 0; at < drops.length; at += 5) {
			int i = at / 5;
			float near = 0.3F + 0.7F * spread(i * 5 + 11);
			float length = 30 + 50 * near;
			double x = spread(i * 5 + 12) * c.width + driftX * near * 1.6;
			double y = spread(i * 5 + 13) * c.height * 7 + time * (900 + 900 * near) + driftY * near * 1.6;
			drops[at] = (float) (x - Math.floor(x / c.width) * c.width);
			drops[at + 1] = (float) (y % (c.height + length)) - length;
			drops[at + 2] = 1 + 1.4F * near;
			drops[at + 3] = length;
			drops[at + 4] = 0.16F + 0.5F * near;
		}
		c.bars(drops, 0x00B9C6F5, 0xFFC9D4FA);

		float[] splashes = new float[Math.round(SPLASHES * heavy) * 5];
		for (int at = 0; at < splashes.length; at += 5) {
			int i = at / 5;
			double life = time * 2.6 + spread(i * 5 + 21);
			int round = (int) (long) life;
			float age = (float) (life - Math.floor(life));
			float depth = spread(i * 31 + round * 17 + 3);
			float w = (3 + 9 * age) * (0.4F + 0.8F * depth);
			splashes[at] = spread(i * 37 + round * 13 + 5) * c.width - w / 2;
			splashes[at + 1] = c.height * (0.56F + 0.44F * depth);
			splashes[at + 2] = w;
			splashes[at + 3] = 3;
			splashes[at + 4] = 0.7F * (1 - age);
		}
		c.bars(splashes, 0xFFC9D4FA, 0xFFC9D4FA);
	}

	/** Banks of fog that drift past, thickest over the ground. */
	private static void mist(Canvas c, Look look, float driftX, float driftY) {
		double time = Util.getMillis() / 1000.0;
		int color = Palette.mix(look.night(), 0xFFC4C9DE, 0.35F);
		for (int i = 0; i < CLOUDS; i++) {
			float size = 260 + 220 * spread(i * 7 + 51);
			double across = spread(i * 7 + 52) * (c.width + size * 2) + time * (12 + 16 * spread(i * 7 + 53));
			float x = (float) (across % (c.width + size * 2)) - size + driftX;
			c.glow(x, c.height * (0.42F + 0.4F * spread(i * 7 + 54)) + driftY, size, Palette.fade(color, 0.15F));
		}
	}

	/** Lights that wander low over the grass, and go out and on again. */
	private static void fireflies(Canvas c, float driftX, float driftY) {
		double time = Util.getMillis() / 1000.0;
		float[] sparks = new float[FIREFLIES * 4];
		for (int i = 0; i < FIREFLIES; i++) {
			float near = 0.35F + 0.65F * spread(i * 5 + 11);
			double pace = 0.25 + 0.3 * spread(i * 5 + 14);
			float x = spread(i * 5 + 12) * c.width + driftX * near * 1.6F
				+ (float) (Math.sin(time * pace + i) * 70 + Math.sin(time * pace * 2.3 + i * 2) * 24) * near;
			float y = c.height * (0.36F + 0.5F * spread(i * 5 + 13)) + driftY * near * 1.6F
				+ (float) (Math.cos(time * pace * 1.4 + i * 3) * 34) * near;
			float lit = Math.max(0, (float) Math.sin(time * (0.7 + spread(i * 5 + 15)) + i * 1.7));
			float side = 3 + 3 * near;
			c.glow(x + side / 2, y + side / 2, 38 * near, Palette.fade(0xD9D6F26A, lit));
			sparks[i * 4] = x;
			sparks[i * 4 + 1] = y;
			sparks[i * 4 + 2] = side;
			sparks[i * 4 + 3] = lit;
		}
		c.squares(sparks, 0xFFF1FFB0);
	}
}
