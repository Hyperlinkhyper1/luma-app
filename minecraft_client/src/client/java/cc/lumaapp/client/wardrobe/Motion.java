package cc.lumaapp.client.wardrobe;

import net.minecraft.client.renderer.entity.state.AvatarRenderState;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/**
 * What the parts of a cosmetic move by: the time, in degrees how the game's
 * own cape would hang, and for an aura the limbs it has to stay out of.
 */
record Motion(float seconds, float lift, float sway, @Nullable Limbs limbs) {
	private static final long START_OVER = 3_600_000;

	static Motion of(AvatarRenderState state, @Nullable Limbs limbs) {
		return new Motion(now(), 6 + state.capeLean / 2 + state.capeFlap, state.capeLean2 / 2, limbs);
	}

	static Motion standing() {
		return new Motion(now(), 0, 0, null);
	}

	/** Starts over every hour: a float would lose the small steps of a computer that is on for days. */
	private static float now() {
		return Util.getMillis() % START_OVER / 1000.0F;
	}
}
