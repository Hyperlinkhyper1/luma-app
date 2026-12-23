package cc.lumaapp.client.wardrobe;

import net.minecraft.client.CameraType;
import net.minecraft.client.Minecraft;
import net.minecraft.client.player.LocalPlayer;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/**
 * Plays an emote with the player. The camera goes round to their face, and the
 * mouse moves it around them until they do something else.
 */
public final class Emotes {
	/** Seconds to go into an emote and out of it. */
	static final float EASING = 0.16F;
	private static final float FROM_THE_SIDE = 155;
	private static final float FROM_ABOVE = 10;
	private static final double DEGREES_PER_STEP = 0.15;

	/** Who does it. Someone new after a death or in another world stands still. */
	private static @Nullable LocalPlayer actor;
	private static @Nullable Emote playing;
	private static double playedFor;
	/** Counts the emotes, so the same one twice in a row is still two. */
	private static int run;
	private static @Nullable Emote leaving;
	private static double leftAt;
	private static double leavingFor;
	private static long frameAt;

	private static boolean steering;
	private static CameraType cameraBefore = CameraType.FIRST_PERSON;
	private static float yaw;
	private static float pitch;

	private Emotes() {
	}

	public static void play(Emote emote) {
		Minecraft minecraft = Minecraft.getInstance();
		LocalPlayer player = minecraft.player;
		if (player == null || busy(player)) {
			return;
		}
		actor = player;
		playing = emote;
		playedFor = 0;
		run++;
		leaving = null;
		frameAt = Util.getMillis();
		if (!steering) {
			steering = true;
			cameraBefore = minecraft.options.getCameraType();
			yaw = player.getYRot() + FROM_THE_SIDE;
			pitch = FROM_ABOVE;
			minecraft.options.setCameraType(CameraType.THIRD_PERSON_BACK);
		}
	}

	public static void stop() {
		if (playing != null) {
			leaving = playing;
			leftAt = playedFor;
			leavingFor = 0;
			playing = null;
		}
		if (steering) {
			steering = false;
			Minecraft.getInstance().options.setCameraType(cameraBefore);
		}
	}

	public static @Nullable Emote playing() {
		return playing;
	}

	static double playedFor() {
		return playedFor;
	}

	static int run() {
		return run;
	}

	/** Runs once a frame while a world is on screen. */
	public static void frame(Minecraft minecraft) {
		long now = Util.getMillis();
		double passed = minecraft.isPaused() ? 0 : Math.min(0.25, (now - frameAt) / 1000.0);
		frameAt = now;
		if (leaving != null) {
			leavingFor += passed;
			if (leavingFor > EASING) {
				leaving = null;
			}
		}
		if (playing == null) {
			return;
		}
		playedFor += passed;
		if (steering && minecraft.options.getCameraType() != CameraType.THIRD_PERSON_BACK) {
			steering = false;
		}
		LocalPlayer player = minecraft.player;
		if (player == null || player != actor || busy(player) || acts(minecraft, player) || !playing.loops && playedFor >= playing.length) {
			stop();
		}
	}

	/** Doing something an emote does not go with. */
	private static boolean busy(LocalPlayer player) {
		return !player.isAlive() || player.isSpectator() || player.isPassenger() || player.isSleeping()
			|| player.isFallFlying() || player.isVisuallySwimming() || player.isUsingItem();
	}

	private static boolean acts(Minecraft minecraft, LocalPlayer player) {
		var keys = player.input.keyPresses;
		return keys.forward() || keys.backward() || keys.left() || keys.right() || keys.jump() || keys.shift()
			|| player.hurtTime > 0 || minecraft.options.keyAttack.isDown() || minecraft.options.keyUse.isDown();
	}

	static @Nullable EmotePose pose() {
		if (actor == null || actor != Minecraft.getInstance().player) {
			return null;
		}
		if (playing != null) {
			return EmotePose.of(playing, playedFor, (float) (playedFor / EASING));
		}
		return EmotePose.of(leaving, leftAt, (float) (1 - leavingFor / EASING));
	}

	/** Turns the camera instead of the player. False when it is not the emote's to turn. */
	public static boolean look(double x, double y) {
		if (!steering) {
			return false;
		}
		yaw += (float) (x * DEGREES_PER_STEP);
		pitch = Math.clamp(pitch + (float) (y * DEGREES_PER_STEP), -30, 80);
		return true;
	}

	public static boolean steers() {
		return steering;
	}

	public static float yaw() {
		return yaw;
	}

	public static float pitch() {
		return pitch;
	}
}
