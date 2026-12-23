package cc.lumaapp.client.mixin;

import cc.lumaapp.client.wardrobe.Dressing;
import com.mojang.blaze3d.vertex.PoseStack;
import net.minecraft.client.entity.ClientAvatarEntity;
import net.minecraft.client.model.geom.ModelPart;
import net.minecraft.client.model.player.PlayerModel;
import net.minecraft.client.renderer.SubmitNodeCollector;
import net.minecraft.client.renderer.entity.EntityRendererProvider;
import net.minecraft.client.renderer.entity.LivingEntityRenderer;
import net.minecraft.client.renderer.entity.player.AvatarRenderer;
import net.minecraft.client.renderer.entity.state.AvatarRenderState;
import net.minecraft.resources.Identifier;
import net.minecraft.world.entity.Avatar;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Unique;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.ModifyVariable;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(AvatarRenderer.class)
abstract class AvatarRendererMixin<T extends Avatar & ClientAvatarEntity> extends LivingEntityRenderer<T, AvatarRenderState, PlayerModel> {
	@Unique
	private boolean luma$slim;

	private AvatarRendererMixin(EntityRendererProvider.Context context, PlayerModel model, float shadow) {
		super(context, model, shadow);
	}

	@Inject(method = "<init>", at = @At("TAIL"))
	private void luma$addOutfit(EntityRendererProvider.Context context, boolean slim, CallbackInfo info) {
		luma$slim = slim;
		addLayer(new Dressing(this, slim));
	}

	@Inject(
		method = "extractRenderState(Lnet/minecraft/world/entity/Avatar;Lnet/minecraft/client/renderer/entity/state/AvatarRenderState;F)V",
		at = @At("TAIL")
	)
	private void luma$dress(Avatar avatar, AvatarRenderState state, float partialTicks, CallbackInfo info) {
		Dressing.prepare(avatar, state);
	}

	/** Called renderHand before 26.4 and submitHand since. */
	@ModifyVariable(method = {"renderHand", "submitHand"}, at = @At("HEAD"), argsOnly = true)
	private boolean luma$ownSleeve(boolean sleeve) {
		return sleeve && !Dressing.hidesSleeve();
	}

	@Inject(method = {"renderHand", "submitHand"}, at = @At("TAIL"))
	private void luma$dressArm(
		PoseStack stack, SubmitNodeCollector collector, int light, Identifier skin, ModelPart arm, boolean sleeve, CallbackInfo info
	) {
		Dressing.submitArm(stack, collector, light, getModel(), arm, luma$slim);
	}
}
