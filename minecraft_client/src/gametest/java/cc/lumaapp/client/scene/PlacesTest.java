package cc.lumaapp.client.scene;

import java.util.List;
import net.minecraft.world.level.block.DoorBlock;
import org.joml.Vector2f;
import org.joml.Vector3f;

/** Every shop can be walked to in every season, and everything in it can be reached. */
public final class PlacesTest {
	private PlacesTest() {
	}

	public static void everythingCanBeReached() {
		Vector3f home = SceneRenderer.playerFeet();
		for (Season season : Season.values()) {
			for (Weather weather : new Weather[] {Weather.SEASON, Weather.SNOW}) {
				Village blocks = new Village(new Look(season, weather));
				oneDoorEach(blocks);
				Ground village = new Ground(blocks);
				for (Shop shop : Shop.values()) {
					reach(village, new Vector2f(home.x, home.z), shop.doorstep(), shop + " in " + season);
					reach(village, new Vector2f(shop.doorstep()[0], shop.doorstep()[1]), new float[] {home.x, home.z}, "the way back from " + shop);
				}
			}
		}
		for (Shop shop : Shop.values()) {
			Ground room = new Ground(new ShopRoom(shop));
			Vector2f door = new Vector2f(ShopRoom.MIDDLE, ShopRoom.DOOR_Z);
			for (Shop.Stand stand : shop.stands) {
				reach(room, door, new float[] {stand.frontX(), stand.frontZ()}, stand + " in " + shop);
			}
			reach(room, door, new float[] {ShopRoom.CHAT_X, ShopRoom.CHAT_Z}, "the shopkeeper of " + shop);
		}
	}

	private static void oneDoorEach(Village village) {
		for (Shop shop : Shop.values()) {
			int doors = 0;
			for (int x = 0; x < village.width; x++) {
				for (int z = 0; z < village.depth; z++) {
					if (shop.hasDoor(x, z) && village.get(x, Village.GROUND + 1, z).getBlock() instanceof DoorBlock) {
						doors++;
					}
				}
			}
			if (doors != 1) {
				throw new AssertionError(shop + " has " + doors + " doors");
			}
		}
	}

	private static void reach(Ground ground, Vector2f from, float[] to, String what) {
		List<Vector2f> path = ground.path(from, new Vector2f(to[0], to[1]));
		Vector2f end = path.getLast();
		if (end.distance(to[0], to[1]) > 0.05F) {
			throw new AssertionError("The way to " + what + " ends at " + end);
		}
		Vector2f at = from;
		for (Vector2f corner : path) {
			int steps = (int) Math.ceil(at.distance(corner) / 0.1F);
			for (int i = 1; i <= steps; i++) {
				Vector2f spot = new Vector2f(at).lerp(corner, i / (float) steps);
				if (Float.isNaN(ground.height(spot.x, spot.y))) {
					throw new AssertionError("The way to " + what + " goes through something at " + spot);
				}
			}
			at = corner;
		}
	}
}
