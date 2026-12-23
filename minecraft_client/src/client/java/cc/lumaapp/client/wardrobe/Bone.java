package cc.lumaapp.client.wardrobe;

import java.util.Map;
import net.minecraft.client.model.HumanoidModel;
import net.minecraft.client.model.geom.ModelPart;
import org.joml.Matrix4f;

/**
 * What a cosmetic hangs on and an emote moves. The catalogue measures in
 * pixels, 16 to a block, with y up from the feet and the player facing +z.
 * Minecraft's models count down from the neck and face -z.
 */
enum Bone {
	ROOT("root", 0, 24),
	/** Bends the body, head and arms together from the hips. Only emotes use it. */
	TORSO("torso", 0, 12),
	HEAD("head", 0, 24),
	BODY("body", 0, 24),
	RIGHT_ARM("rightArm", -5, 22),
	LEFT_ARM("leftArm", 5, 22),
	RIGHT_LEG("rightLeg", -2, 12),
	LEFT_LEG("leftLeg", 2, 12);

	private static final Map<String, Bone> BY_ID = Map.of(
		"root", ROOT, "torso", TORSO, "head", HEAD, "body", BODY,
		"rightArm", RIGHT_ARM, "leftArm", LEFT_ARM, "rightLeg", RIGHT_LEG, "leftLeg", LEFT_LEG);

	final String id;
	/** Where Minecraft's model part has its own origin, in the catalogue's space. */
	final float originX;
	final float originY;

	Bone(String id, float originX, float originY) {
		this.id = id;
		this.originX = originX;
		this.originY = originY;
	}

	static Bone of(String id) {
		Bone bone = BY_ID.get(id);
		if (bone == null) {
			throw new IllegalArgumentException("No bone is called " + id);
		}
		return bone;
	}

	boolean isArm() {
		return this == RIGHT_ARM || this == LEFT_ARM;
	}

	/** Whether it goes along when the torso bends. */
	boolean onTorso() {
		return this == HEAD || this == BODY || isArm();
	}

	/** The catalogue's space, for something that hangs on this bone, with {@code pose} at the bone. */
	Matrix4f space(Matrix4f pose) {
		return new Matrix4f(pose).scale(1 / 16.0F, -1 / 16.0F, -1 / 16.0F).translate(-originX, -originY, 0);
	}

	ModelPart in(HumanoidModel<?> model) {
		return switch (this) {
			case ROOT, TORSO -> model.root();
			case HEAD -> model.head;
			case BODY -> model.body;
			case RIGHT_ARM -> model.rightArm;
			case LEFT_ARM -> model.leftArm;
			case RIGHT_LEG -> model.rightLeg;
			case LEFT_LEG -> model.leftLeg;
		};
	}
}
