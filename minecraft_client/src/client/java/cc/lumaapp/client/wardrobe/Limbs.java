package cc.lumaapp.client.wardrobe;

import com.mojang.blaze3d.vertex.PoseStack;
import net.minecraft.client.model.HumanoidModel;
import org.joml.Matrix4f;
import org.joml.Vector3f;

/**
 * Where the player's head, body, arms and legs are, for an aura to stay out
 * of. The launcher works out the same in {@code avatar_model.dart}: a change
 * belongs in both.
 */
final class Limbs {
	/** Room for clothes between the player and what circles them. */
	private static final float GAP = 0.75F;
	/** What is this much higher or lower still counts as being at its height. */
	private static final float LEVEL = 1.5F;
	private static final Bone[] BONES = {Bone.HEAD, Bone.BODY, Bone.RIGHT_ARM, Bone.LEFT_ARM, Bone.RIGHT_LEG, Bone.LEFT_LEG};

	/** Eight for each limb: right or left, plus 2 for the upper ones, plus 4 for those in front. */
	private final Vector3f[] corners = new Vector3f[BONES.length * 8];

	private Limbs() {
	}

	/** The limbs of a model that was just posed, with {@code stack} at its root. */
	static Limbs of(HumanoidModel<?> model, PoseStack stack, boolean slim) {
		Limbs limbs = new Limbs();
		int next = 0;
		for (Bone bone : BONES) {
			stack.pushPose();
			bone.in(model).translateAndRotate(stack);
			Matrix4f place = bone.space(stack.last().pose());
			float[] box = box(bone, slim ? 3 : 4);
			for (int i = 0; i < 8; i++) {
				limbs.corners[next++] = place.transformPosition(
					new Vector3f(box[(i & 1) * 3], box[(i >> 1 & 1) * 3 + 1], box[(i >> 2) * 3 + 2]));
			}
			stack.popPose();
		}
		return limbs;
	}

	private static float[] box(Bone bone, float arm) {
		return switch (bone) {
			case HEAD -> new float[] {-4, 24, -4, 4, 32, 4};
			case RIGHT_ARM -> new float[] {-4 - arm, 12, -2, -4, 24, 2};
			case LEFT_ARM -> new float[] {4, 12, -2, 4 + arm, 24, 2};
			case RIGHT_LEG -> new float[] {-4, 0, -2, 0, 12, 2};
			case LEFT_LEG -> new float[] {0, 0, -2, 4, 12, 2};
			default -> new float[] {-4, 12, -2, 4, 24, 2};
		};
	}

	/**
	 * How far something has to stay from {@code pivot}, in the space of
	 * {@code place}, to be outside the player. Limbs that are higher or lower
	 * count for less the further they are, so an arm that comes down is made
	 * room for in time.
	 */
	float reach(Matrix4f place, float[] pivot) {
		Matrix4f back = place.invertAffine(new Matrix4f());
		Vector3f[] at = new Vector3f[corners.length];
		for (int i = 0; i < at.length; i++) {
			at[i] = back.transformPosition(corners[i], new Vector3f()).sub(pivot[0], pivot[1], pivot[2]);
		}
		float most = 0;
		for (int i = 0; i < at.length; i++) {
			Vector3f from = at[i];
			most = Math.max(most, spread(from.x, from.y, from.z));
			for (int side = 1; side <= 4; side *= 2) {
				if ((i & side) != 0) {
					continue;
				}
				Vector3f to = at[i | side];
				for (float height = -LEVEL; height <= LEVEL; height += 2 * LEVEL) {
					float part = (height - from.y) / (to.y - from.y);
					if (part > 0 && part < 1) {
						most = Math.max(most, spread(from.x + (to.x - from.x) * part, height, from.z + (to.z - from.z) * part));
					}
				}
			}
		}
		return most + GAP;
	}

	private static float spread(float x, float y, float z) {
		return (float) Math.sqrt(x * x + z * z) - Math.max(0, Math.abs(y) - LEVEL);
	}
}
