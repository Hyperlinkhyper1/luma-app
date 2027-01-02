package cc.lumaapp.client.scene;

import java.util.ArrayList;
import java.util.List;
import java.util.Random;
import net.minecraft.client.Minecraft;
import net.minecraft.client.renderer.entity.state.AvatarRenderState;
import net.minecraft.client.resources.sounds.SimpleSoundInstance;
import net.minecraft.client.resources.sounds.SoundInstance;
import net.minecraft.resources.Identifier;
import net.minecraft.sounds.SoundSource;
import net.minecraft.util.RandomSource;
import org.joml.Vector2f;
import org.jspecify.annotations.Nullable;

/** Someone on foot behind the menu: along a path, or the way the keys point. */
public final class Walker {
	private static final float STEP = 1.55F;
	private static final Random CHANCE = new Random();

	private final float speed;
	private float x;
	private float y;
	private float z;
	private float yaw;
	private float faces;
	private final List<Vector2f> path = new ArrayList<>();
	private float pace;
	private float strides;
	private float sinceStep;

	/** {@code speed} is in blocks a second, where the game itself walks 4.3 and runs 5.6. */
	public Walker(float speed) {
		this.speed = speed;
	}

	public float x() {
		return x;
	}

	public float y() {
		return y;
	}

	public float z() {
		return z;
	}

	/** Which way they look, in the game's degrees: 0 is towards the camera. */
	public float yaw() {
		return yaw;
	}

	/** 0 standing still, 1 at full speed. */
	public float pace() {
		return pace;
	}

	public boolean walks() {
		return !path.isEmpty();
	}

	/** Puts them down somewhere at once. */
	public void place(float x, float y, float z, float yaw) {
		this.x = x;
		this.y = y;
		this.z = z;
		this.yaw = yaw;
		faces = yaw;
		path.clear();
		pace = 0;
	}

	/** After where they are going already, goes as close to a spot as the ground allows. */
	public void goTo(Ground ground, float toX, float toZ) {
		Vector2f from = path.isEmpty() ? new Vector2f(x, z) : path.getLast();
		path.addAll(ground.path(from, new Vector2f(toX, toZ)));
	}

	/** After where they are going already, goes to a spot in a straight line, whatever is there. */
	public void goStraightTo(float toX, float toZ) {
		path.add(new Vector2f(toX, toZ));
	}

	public void stop() {
		path.clear();
	}

	/** Turns on the spot, the short way round. */
	public void face(float degrees) {
		faces = degrees;
	}

	public void faceTo(float toX, float toZ) {
		faces = towards(toX - x, toZ - z);
	}

	private static float towards(float dx, float dz) {
		return (float) Math.toDegrees(Math.atan2(-dx, dz));
	}

	/**
	 * Moves on by a frame. {@code keyX} and {@code keyZ} are where the keys
	 * point, both 0 for nowhere; they end a walk along a path. {@code sound}
	 * is what the steps sound like.
	 */
	public void update(@Nullable Ground ground, float seconds, float keyX, float keyZ, String sound) {
		float before = strides;
		float room = speed * seconds;
		float goal = 0;
		if (keyX != 0 || keyZ != 0) {
			path.clear();
			float length = (float) Math.hypot(keyX, keyZ);
			faces = towards(keyX, keyZ);
			goal = push(ground, keyX / length * room, keyZ / length * room) ? 1 : 0;
		}
		while (!path.isEmpty() && room > 0) {
			Vector2f next = path.getFirst();
			float left = (float) Math.hypot(next.x - x, next.y - z);
			goal = 1;
			if (left > 0.01F) {
				faces = towards(next.x - x, next.y - z);
			}
			if (left <= room) {
				x = next.x;
				z = next.y;
				path.removeFirst();
			} else {
				x += (next.x - x) / left * room;
				z += (next.y - z) / left * room;
			}
			room -= left;
		}
		pace += (goal - pace) * (1 - (float) Math.exp(-seconds * 11));
		strides += pace * seconds * speed;
		float turn = ((faces - yaw) % 360 + 540) % 360 - 180;
		yaw += turn * (1 - (float) Math.exp(-seconds * 12));
		float under = ground == null ? Float.NaN : ground.height(x, z);
		if (!Float.isNaN(under)) {
			y += (under - y) * (1 - (float) Math.exp(-seconds * 16));
		}
		sinceStep += strides - before;
		if (sinceStep > STEP) {
			sinceStep = 0;
			play("block." + sound + ".step", 0.14F, 0.95F + 0.1F * CHANCE.nextFloat());
		}
	}

	/** Slides along what is in the way. */
	private boolean push(@Nullable Ground ground, float dx, float dz) {
		if (ground == null) {
			return false;
		}
		boolean moved = false;
		if (dx != 0 && ground.free(x + dx, z)) {
			x += dx;
			moved = true;
		}
		if (dz != 0 && ground.free(x, z + dz)) {
			z += dz;
			moved = true;
		}
		return moved;
	}

	/** Lets a figure move its arms and legs the way this one walks. */
	public void pose(AvatarRenderState state) {
		state.bodyRot = yaw;
		state.walkAnimationPos = strides * 4;
		state.walkAnimationSpeed = pace * Math.min(1, speed / 5);
		state.capeLean = pace * 42;
	}

	/** One of the game's own sounds, not coming from anywhere in particular. */
	public static void play(String sound, float volume, float pitch) {
		Minecraft.getInstance().getSoundManager().play(new SimpleSoundInstance(Identifier.withDefaultNamespace(sound), SoundSource.UI,
			volume, pitch, RandomSource.create(), false, 0, SoundInstance.Attenuation.NONE, 0, 0, 0, true));
	}
}
