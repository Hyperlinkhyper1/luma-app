package cc.lumaapp.client.scene;

import cc.lumaapp.client.wardrobe.Slot;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import org.joml.Vector3f;

/** The shops in the village's houses, each with its own places of the wardrobe. */
public enum Shop implements Place {
	HATS("hats", "Halo & Hood", 0, List.of(Slot.HAT, Slot.FACE, Slot.NECK, Slot.SHOULDER),
		Map.of("hat", "beanie", "face", "round_glasses", "neck", "scarf", "top", "holiday_sweater", "bottom", "jeans", "boots", "leather_boots")),
	WONDERS("wonders", "Wings & Wonders", 1, List.of(Slot.WINGS, Slot.CAPE, Slot.PET, Slot.BACK, Slot.TAIL, Slot.AURA),
		Map.of("hat", "wizard_hat", "neck", "moon_pendant", "top", "kimono", "bottom", "cargo_trousers", "boots", "leather_boots")),
	CLOTHES("clothes", "Moonthread", 2, List.of(Slot.TOP, Slot.BOTTOM, Slot.BOOTS, Slot.GLOVES, Slot.BELT),
		Map.of("face", "round_glasses", "neck", "bow_tie", "top", "varsity_jacket", "bottom", "pleated_skirt", "boots", "sneakers",
			"belt", "tool_belt"));

	private static final float[] SKY_LIGHT = {0.50F, 0.47F, 0.49F};
	private static final float[] SIDE_LIGHT = {0.36F, 0.33F, 0.30F};

	/** Where a mannequin stands and looks, where to stand to see it, and what it shows: the {@code number}th pick of a place. */
	public record Stand(float x, float y, float z, float yaw, float frontX, float frontZ, Slot slot, int number) {
	}

	public final String id;
	/** A name of its own, so the same in every language. */
	public final String title;
	public final List<Slot> slots;
	/** What the shopkeeper wears, by place. */
	public final Map<String, String> uniform;
	public final List<Stand> stands;
	private final int house;

	Shop(String id, String title, int house, List<Slot> slots, Map<String, String> uniform) {
		this.id = id;
		this.title = title;
		this.house = house;
		this.slots = slots;
		this.uniform = uniform;
		this.stands = arrange(slots);
	}

	private static List<Stand> arrange(List<Slot> slots) {
		List<Stand> stands = new ArrayList<>();
		for (int i = 0; i < ShopRoom.STANDS.length; i++) {
			float[] at = ShopRoom.STANDS[i];
			Slot slot = slots.get(i % slots.size());
			// What hangs on the back is shown from behind, turned a little.
			float yaw = slot.behind() ? at[3] + 180 - Math.signum(at[3] == 0 ? at[0] - ShopRoom.MIDDLE : at[3]) * 28 : at[3];
			stands.add(new Stand(at[0], at[1], at[2], yaw, at[4], at[5], slot, i / slots.size()));
		}
		return List.copyOf(stands);
	}

	private int[] house() {
		return Village.HOUSES[house];
	}

	/** Whether the door at this block of the village is this shop's. */
	boolean hasDoor(int x, int z) {
		int[] house = house();
		return x == (house[0] + house[0] + house[2] - 1) / 2 && z == house[1] + house[3] - 1;
	}

	/** Just outside the door, in the village. */
	public float[] doorstep() {
		int[] house = house();
		return new float[] {(house[0] + house[0] + house[2] - 1) / 2 + 0.5F, house[1] + house[3] + 0.6F};
	}

	/** Just inside the door, in the village. */
	public float[] hall() {
		float[] step = doorstep();
		return new float[] {step[0], step[1] - 2.2F};
	}

	/** The corners of the house, to know where it is on screen. */
	public List<Vector3f> corners() {
		int[] house = house();
		List<Vector3f> corners = new ArrayList<>();
		for (int i = 0; i < 8; i++) {
			corners.add(new Vector3f(
				house[0] + ((i & 1) == 0 ? 0 : house[2]),
				Village.GROUND + 1 + ((i & 2) == 0 ? 0 : house[4] + 3),
				house[1] + ((i & 4) == 0 ? house[3] / 2.0F : house[3])));
		}
		return corners;
	}

	/** Above the door, in the village. */
	public Vector3f sign() {
		float[] step = doorstep();
		return new Vector3f(step[0], Village.GROUND + 5.4F, step[1]);
	}

	@Override
	public BlockGrid grid() {
		return new ShopRoom(this);
	}

	@Override
	public float skyLight(int channel) {
		return SKY_LIGHT[channel];
	}

	@Override
	public float moonLight(int channel) {
		return SIDE_LIGHT[channel];
	}

	@Override
	public float lampLight() {
		return 0.45F;
	}

	@Override
	public int night() {
		return 0xFF0C0919;
	}

	@Override
	public float sight() {
		return 10;
	}

	@Override
	public int water() {
		return 0xFFFFFF;
	}
}
