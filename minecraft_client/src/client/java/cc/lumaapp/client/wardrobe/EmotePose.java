package cc.lumaapp.client.wardrobe;

import net.minecraft.client.model.HumanoidModel;
import net.minecraft.client.model.geom.ModelPart;
import net.minecraft.client.model.geom.PartPose;
import org.joml.Quaternionf;
import org.joml.Vector3f;
import org.jspecify.annotations.Nullable;

/** One moment of an emote, laid over how the player stands: {@code weight} of the way. */
public record EmotePose(Emote emote, double seconds, float weight) {
	private static final Bone[] LIMBS = {Bone.HEAD, Bone.BODY, Bone.RIGHT_ARM, Bone.LEFT_ARM, Bone.RIGHT_LEG, Bone.LEFT_LEG};
	/** The hips, in the model's own space. The torso and the whole player turn around them. */
	private static final float HIPS = 12;

	/** Moves a player model, or armor made to its shape, that the game has just posed. */
	public void apply(HumanoidModel<?> model) {
		float[] torso = emote.pose(Bone.TORSO, seconds);
		Quaternionf bend = torso == null ? null : turned(torso);
		for (Bone bone : LIMBS) {
			ModelPart part = bone.in(model);
			float[] pose = emote.pose(bone, seconds);
			if (pose != null) {
				toward(part, pose);
			}
			if (torso != null && bone.onTorso()) {
				Vector3f at = bend.transform(new Vector3f(part.x, part.y - HIPS, part.z));
				part.setPos(at.x + torso[3] * weight, at.y + HIPS - torso[4] * weight, at.z - torso[5] * weight);
				rotate(part, new Quaternionf(bend).mul(new Quaternionf().rotationZYX(part.zRot, part.yRot, part.xRot)));
			}
		}
		float[] root = emote.pose(Bone.ROOT, seconds);
		if (root != null) {
			place(model.root(), root, turned(root));
		}
	}

	/** Takes along what hangs on the back but is a model of its own, {@code offset} pixels behind the player. */
	public void carry(ModelPart model, float offset) {
		Quaternionf turn = new Quaternionf();
		Vector3f at = new Vector3f(0, 0, offset);
		for (Bone bone : new Bone[] {Bone.TORSO, Bone.ROOT}) {
			float[] pose = emote.pose(bone, seconds);
			if (pose != null) {
				Quaternionf by = turned(pose);
				at.y -= HIPS;
				by.transform(at);
				at.add(pose[3] * weight, HIPS - pose[4] * weight, -pose[5] * weight);
				turn.premul(by);
			}
		}
		model.setPos(at.x, at.y, at.z - offset);
		rotate(model, turn);
	}

	private void place(ModelPart part, float[] pose, Quaternionf turn) {
		Vector3f hips = turn.transform(new Vector3f(0, HIPS, 0));
		part.setPos(pose[3] * weight - hips.x, HIPS - pose[4] * weight - hips.y, -pose[5] * weight - hips.z);
		rotate(part, turn);
	}

	private Quaternionf turned(float[] pose) {
		return new Quaternionf().rotationZYX(
			radians(-shortest(pose[2]) * weight), radians(-shortest(pose[1]) * weight), radians(shortest(pose[0]) * weight));
	}

	/** Goes from where the part is to where the emote wants it, the short way round. */
	private void toward(ModelPart part, float[] pose) {
		PartPose rest = part.getInitialPose();
		part.xRot = turn(part.xRot, pose[0]);
		part.yRot = turn(part.yRot, -pose[1]);
		part.zRot = turn(part.zRot, -pose[2]);
		part.x += (rest.x() + pose[3] - part.x) * weight;
		part.y += (rest.y() - pose[4] - part.y) * weight;
		part.z += (rest.z() - pose[5] - part.z) * weight;
	}

	private float turn(float from, float to) {
		return from + radians(shortest(to - (float) Math.toDegrees(from))) * weight;
	}

	private static void rotate(ModelPart part, Quaternionf turn) {
		Vector3f angles = turn.getEulerAnglesZYX(new Vector3f());
		part.setRotation(angles.x, angles.y, angles.z);
	}

	private static float shortest(float degrees) {
		float turned = (degrees + 180) % 360;
		return (turned < 0 ? turned + 360 : turned) - 180;
	}

	private static float radians(float degrees) {
		return (float) Math.toRadians(degrees);
	}

	static @Nullable EmotePose of(@Nullable Emote emote, double seconds, float weight) {
		return emote == null || weight <= 0 ? null : new EmotePose(emote, seconds, Math.min(1, weight));
	}
}
