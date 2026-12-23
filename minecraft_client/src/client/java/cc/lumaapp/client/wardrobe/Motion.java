package cc.lumaapp.client.wardrobe;

import net.minecraft.client.renderer.entity.state.AvatarRenderState;
import net.minecraft.util.Util;

/** What the parts of a cosmetic move by: the time, and in degrees how the game's own cape would hang. */
record Motion(float seconds, float lift, float sway) {
	private static final long START_OVER = 3_600_000;

	static Motion of(AvatarRenderState state) {
		return new Motion(now(), 6 + state.capeLean / 2 + state.capeFlap, state.capeLean2 / 2);
	}

	static Motion standing() {
		return new Motion(now(), 0, 0);
	}

	/** Starts over every hour: a float would lose the small steps of a computer that is on for days. */
	private static float now() {
		return Util.getMillis() % START_OVER / 1000.0F;
	}
}
