package cc.lumaapp.client.wardrobe;

import com.mojang.blaze3d.vertex.PoseStack;
import java.util.ArrayList;
import java.util.List;
import net.minecraft.client.Minecraft;
import net.minecraft.client.model.geom.ModelPart;
import net.minecraft.client.model.player.PlayerModel;
import net.minecraft.client.player.AbstractClientPlayer;
import net.minecraft.client.renderer.SubmitNodeCollector;
import net.minecraft.client.renderer.entity.LivingEntityRenderer;
import net.minecraft.client.renderer.entity.RenderLayerParent;
import net.minecraft.client.renderer.entity.layers.RenderLayer;
import net.minecraft.client.renderer.entity.state.AvatarRenderState;
import net.minecraft.client.renderer.texture.OverlayTexture;
import net.minecraft.core.component.DataComponents;
import net.minecraft.world.entity.Avatar;
import org.jspecify.annotations.Nullable;

/** Draws the outfit over the player, in third person, in the inventory and on the arm in first person. */
public final class Dressing extends RenderLayer<AvatarRenderState, PlayerModel> {
	private final boolean slim;

	public Dressing(RenderLayerParent<AvatarRenderState, PlayerModel> renderer, boolean slim) {
		super(renderer);
		this.slim = slim;
	}

	/** Gives the player and other players of the client their outfit and emote. */
	public static void prepare(Avatar avatar, AvatarRenderState state) {
		if (avatar == Minecraft.getInstance().player) {
			dress(state);
		} else {
			boolean player = avatar instanceof AbstractClientPlayer;
			dress(state, player ? OtherPlayers.wornBy(avatar.getUUID()) : List.of(), player ? SharedEmotes.poseOf(avatar.getUUID()) : null);
		}
	}

	/** Dresses a state that stands for the player themself. */
	public static void dress(AvatarRenderState state) {
		dress(state, Wardrobe.worn(), Emotes.pose());
	}

	/** Dresses a figure in the shop: the player with what they try on, a mannequin or the shopkeeper. */
	public static void dress(AvatarRenderState state, List<Worn> outfit, @Nullable Emote emote, double seconds) {
		float weight = emote == null ? 0 : (float) Math.min(seconds / Emotes.EASING, emote.loops ? 1 : (emote.length - seconds) / Emotes.EASING);
		dress(state, outfit, EmotePose.of(emote, seconds, weight));
	}

	private static void dress(AvatarRenderState state, List<Worn> outfit, @Nullable EmotePose emote) {
		List<Worn> shown = new ArrayList<>();
		if (!state.isInvisible && !state.isSpectator) {
			for (Worn worn : outfit) {
				if (fits(worn.cosmetic().slot, state)) {
					shown.add(worn);
				}
			}
		}
		// The outfit takes the place of these.
		for (Worn worn : shown) {
			switch (worn.cosmetic().slot) {
				case TOP -> {
					state.showJacket = false;
					state.showLeftSleeve = false;
					state.showRightSleeve = false;
				}
				case BOTTOM -> {
					state.showLeftPants = false;
					state.showRightPants = false;
				}
				case CAPE, BACK, WINGS -> state.showCape = false;
				default -> {
				}
			}
		}
		((Dressed) state).luma$dress(shown, emote);
	}

	/** Armor covers the clothes under it, and an elytra leaves no room on the back. */
	private static boolean fits(Slot slot, AvatarRenderState state) {
		return switch (slot) {
			case HAT, FACE -> state.headEquipment.isEmpty();
			case TOP -> state.chestEquipment.isEmpty() || state.chestEquipment.has(DataComponents.GLIDER);
			case CAPE, BACK, WINGS -> !state.chestEquipment.has(DataComponents.GLIDER);
			case BOTTOM -> state.legsEquipment.isEmpty();
			case BOOTS -> state.feetEquipment.isEmpty();
			default -> true;
		};
	}

	@Override
	public void submit(PoseStack stack, SubmitNodeCollector collector, int light, AvatarRenderState state, float yRot, float xRot) {
		submit(getParentModel(), slim, stack, collector, light, state);
	}

	/** Draws the outfit over a model that {@code state} has just posed. */
	public static void submit(
		PlayerModel model, boolean slim, PoseStack stack, SubmitNodeCollector collector, int light, AvatarRenderState state
	) {
		List<Worn> outfit = ((Dressed) state).luma$worn();
		if (outfit.isEmpty()) {
			return;
		}
		stack.pushPose();
		model.root().translateAndRotate(stack);
		boolean aura = outfit.stream().anyMatch(worn -> worn.cosmetic().slot == Slot.AURA);
		Motion motion = Motion.of(state, aura ? Limbs.of(model, stack, slim) : null);
		stack.popPose();
		int overlay = LivingEntityRenderer.getOverlayCoords(state, 0);
		boolean armored = !state.chestEquipment.isEmpty();
		for (Worn worn : outfit) {
			for (Cosmetic.Part part : worn.parts()) {
				stack.pushPose();
				model.root().translateAndRotate(stack);
				if (part.bone != Bone.ROOT) {
					part.bone.in(model).translateAndRotate(stack);
				}
				if (armored && worn.cosmetic().slot.onBack()) {
					stack.translate(0, -0.053125F, 0.06875F);
				}
				submit(worn, part, stack, collector, slim, motion, light, overlay);
				stack.popPose();
			}
		}
	}

	private static void submit(
		Worn worn, Cosmetic.Part part, PoseStack stack, SubmitNodeCollector collector, boolean slim, Motion motion, int light, int overlay
	) {
		int below = worn.cosmetic().frameTop(motion.seconds(), worn.texels()[1]);
		collector.submitCustomGeometry(stack, worn.renderType(),
			(pose, out) -> part.draw(pose, out, worn.texels(), below, worn.offset(), slim, motion, light, overlay));
	}

	/** Whether something with sleeves is worn, so the skin's own should not show through. */
	public static boolean hidesSleeve() {
		return Wardrobe.worn().stream().anyMatch(worn -> worn.cosmetic().slot == Slot.TOP);
	}

	/** Sleeves and gloves on the player's own arm in first person. */
	public static void submitArm(PoseStack stack, SubmitNodeCollector collector, int light, PlayerModel model, ModelPart arm, boolean slim) {
		Bone bone = arm == model.rightArm ? Bone.RIGHT_ARM : Bone.LEFT_ARM;
		Motion motion = Motion.standing();
		for (Worn worn : Wardrobe.worn()) {
			for (Cosmetic.Part part : worn.parts()) {
				if (part.bone == bone) {
					stack.pushPose();
					arm.translateAndRotate(stack);
					submit(worn, part, stack, collector, slim, motion, light, OverlayTexture.NO_OVERLAY);
					stack.popPose();
				}
			}
		}
	}
}
