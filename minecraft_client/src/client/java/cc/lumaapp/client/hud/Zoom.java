package cc.lumaapp.client.hud;

import cc.lumaapp.client.data.ClientConfig;
import net.minecraft.util.Util;

/** Hold the zoom key to look closer; the scroll wheel changes how close. */
public final class Zoom {
	public static final float WEAKEST = 1.5F;
	public static final float STRONGEST = 10.0F;
	private static final float CLOSEST = 20.0F;
	private static boolean held;
	private static float target = 1.0F;
	private static float now = 1.0F;
	private static long last;

	private Zoom() {
	}

	public static void setHeld(boolean value) {
		if (value && !held) {
			target = Math.clamp(ClientConfig.get().zoomStrength, WEAKEST, STRONGEST);
		}
		held = value;
	}

	public static boolean held() {
		return held;
	}

	public static void scroll(double amount) {
		target = Math.clamp(target * (amount > 0 ? 1.2F : 1 / 1.2F), WEAKEST, CLOSEST);
	}

	/** How much closer everything looks this frame; 1 is not at all. */
	public static float amount() {
		long time = Util.getMillis();
		float seconds = Math.min(0.1F, (time - last) / 1000.0F);
		last = time;
		float goal = held ? target : 1.0F;
		now += (goal - now) * (1 - (float) Math.exp(-seconds * 16));
		if (Math.abs(goal - now) < 0.01F) {
			now = goal;
		}
		return now;
	}

	public static float current() {
		return now;
	}
}
