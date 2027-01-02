package cc.lumaapp.client.menu;

import cc.lumaapp.client.scene.Ground;
import cc.lumaapp.client.scene.Look;
import cc.lumaapp.client.scene.SceneRenderer;
import cc.lumaapp.client.scene.Season;
import cc.lumaapp.client.scene.Shop;
import cc.lumaapp.client.scene.Walker;
import org.joml.Vector3f;
import org.jspecify.annotations.Nullable;

/** The player's way through the village: from the middle of the path into one of the shops, and back again. */
final class Stroll {
	private static final float DOOR_OPENS = 3.2F;
	private static final float INDOORS = 1.1F;

	private final Walker walker = new Walker(6.6F);
	private final float[] doors = new float[Shop.values().length];
	private final boolean[] open = new boolean[doors.length];
	private @Nullable Shop goal;
	private @Nullable Shop from;
	private @Nullable Shop pointed;
	private boolean hurried;
	private boolean placed;
	private float away;
	private float veil;

	/** Sets off for a shop. */
	void goTo(Shop shop, Ground ground) {
		goal = shop;
		from = null;
		hurried = false;
		float[] step = shop.doorstep();
		float[] hall = shop.hall();
		walker.stop();
		walker.goTo(ground, step[0], step[1]);
		walker.goStraightTo(hall[0], hall[1]);
	}

	/** Goes in without walking the rest of the way. */
	void hurry() {
		hurried = true;
	}

	/** Changes their mind on the way to a shop. */
	void turnBack(@Nullable Ground ground) {
		goal = null;
		walker.stop();
		if (ground != null) {
			Vector3f home = SceneRenderer.playerFeet();
			walker.goTo(ground, home.x, home.z);
		}
	}

	/** Steps out of a shop's door and walks back to the path. */
	void comeOutOf(Shop shop, @Nullable Ground ground) {
		goal = null;
		from = shop;
		veil = 1;
		float[] hall = shop.hall();
		float[] step = shop.doorstep();
		Vector3f home = SceneRenderer.playerFeet();
		if (ground == null) {
			walker.place(home.x, home.y, home.z, 0);
			return;
		}
		walker.place(hall[0], home.y, hall[1], 0);
		walker.goStraightTo(step[0], step[1] + 0.4F);
		walker.goTo(ground, home.x, home.z);
	}

	/** Lets the door of a shop that is pointed at stand ajar. */
	void point(@Nullable Shop shop) {
		pointed = shop;
	}

	/** Whether they are on their way into a shop. */
	boolean goes() {
		return goal != null;
	}

	/** The shop they just walked into, once it is dark enough to change places. */
	@Nullable Shop arrived() {
		return goal != null && veil >= 1 ? goal : null;
	}

	Walker walker() {
		return walker;
	}

	float[] doors() {
		return doors.clone();
	}

	/** 0 at home on the path, 1 on the way. */
	float away() {
		return away;
	}

	/** How dark it is because of a door they go through. */
	float veil() {
		return veil;
	}

	void update(@Nullable Ground ground, float seconds) {
		if (!placed) {
			placed = true;
			Vector3f home = SceneRenderer.playerFeet();
			walker.place(home.x, home.y, home.z, 0);
		}
		walker.update(ground, seconds, 0, 0, snowy() ? "snow" : "stone");
		if (!walker.walks()) {
			walker.face(0);
		}
		boolean walking = goal != null || walker.walks();
		away += ((walking ? 1 : 0) - away) * (1 - (float) Math.exp(-seconds * 2.4F));
		boolean indoors = goal != null && (hurried || walker.z() < goal.doorstep()[1] - INDOORS);
		veil = Math.clamp(veil + (indoors ? seconds / 0.35F : -seconds / 0.45F), 0, 1);
		for (Shop shop : Shop.values()) {
			swing(shop, seconds);
		}
	}

	private static boolean snowy() {
		Look look = SceneRenderer.INSTANCE.shown();
		return look != null && look.season() == Season.WINTER;
	}

	private void swing(Shop shop, float seconds) {
		float[] step = shop.doorstep();
		boolean near = Math.hypot(walker.x() - step[0], walker.z() - step[1]) < DOOR_OPENS;
		boolean wide = near && (goal == shop || from == shop && walker.walks());
		int door = shop.ordinal();
		if (wide != open[door]) {
			open[door] = wide;
			Walker.play(wide ? "block.wooden_door.open" : "block.wooden_door.close", 0.35F, 1);
		}
		float goalAngle = wide ? 1 : pointed == shop ? 0.18F : 0;
		doors[door] += (goalAngle - doors[door]) * (1 - (float) Math.exp(-seconds * 9));
	}
}
