package cc.lumaapp.client.menu;

import cc.lumaapp.client.scene.SceneRenderer;
import cc.lumaapp.client.ui.Canvas;
import net.minecraft.util.Util;

/** luma's night sky: the crescent from its logo, stars, and falling snow. */
final class Night {
	private static final int STARS = 150;
	private static final int FLAKES = 130;

	private Night() {
	}

	private static float spread(int seed) {
		int h = seed * 0x9E3779B1;
		h ^= h >>> 15;
		h *= 0x85EBCA77;
		h ^= h >>> 13;
		return (h >>> 1) / (float) Integer.MAX_VALUE;
	}

	static void sky(Canvas c, float driftX, float driftY) {
		float horizon = c.height * 0.62F;
		c.gradient(0, 0, c.width, horizon, 0xFF0C0919, SceneRenderer.NIGHT);
		c.fill(0, horizon, c.width, c.height - horizon + 1, SceneRenderer.NIGHT);
		double time = Util.getMillis() / 1000.0;
		float[] stars = new float[STARS * 4];
		for (int i = 0; i < STARS; i++) {
			float height = spread(i * 3 + 2);
			stars[i * 4] = spread(i * 3 + 1) * (c.width + 60) - 30 + driftX * 0.3F;
			stars[i * 4 + 1] = height * c.height * 0.5F + driftY * 0.3F;
			stars[i * 4 + 2] = i % 9 == 0 ? 4 : 2.4F;
			float twinkle = 0.65F + 0.35F * (float) Math.sin(time * (0.6 + spread(i + 900)) + i);
			stars[i * 4 + 3] = twinkle * (1 - height * 0.8F);
		}
		c.squares(stars, 0xFFE8E0FF);
		float moonX = c.width * 0.3F + driftX * 0.5F;
		float moonY = c.height * 0.17F + driftY * 0.5F;
		c.glow(moonX, moonY, 260, 0x4CB49DF5);
		c.crescent(moonX, moonY, 52, 0xFFE8E0FF);
	}

	static void snow(Canvas c, float driftX, float driftY) {
		double time = Util.getMillis() / 1000.0;
		float[] flakes = new float[FLAKES * 4];
		for (int i = 0; i < FLAKES; i++) {
			float near = 0.35F + 0.65F * spread(i * 5 + 11);
			double sway = Math.sin(time * 0.7 + i) * 14 * near;
			double x = spread(i * 5 + 12) * c.width + time * 16 * near + sway + driftX * near * 1.6;
			double y = spread(i * 5 + 13) * c.height + time * 52 * near + driftY * near * 1.6;
			flakes[i * 4] = (float) Math.floorMod((long) (x * 16), (long) (c.width * 16)) / 16;
			flakes[i * 4 + 1] = (float) Math.floorMod((long) (y * 16), (long) (c.height * 16)) / 16;
			flakes[i * 4 + 2] = 2 + 4 * near;
			flakes[i * 4 + 3] = 0.18F + 0.5F * near;
		}
		c.squares(flakes, 0xFFF0EEFF);
	}
}
