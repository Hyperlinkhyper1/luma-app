package cc.lumaapp.client.mixin;

import cc.lumaapp.client.wardrobe.Dressed;
import cc.lumaapp.client.wardrobe.EmotePose;
import net.minecraft.client.model.HumanoidModel;
import net.minecraft.client.renderer.entity.state.HumanoidRenderState;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

/** The player and the armor on them are all such models, so they move together. */
@Mixin(HumanoidModel.class)
abstract class HumanoidModelMixin {
	@Inject(method = "setupAnim(Lnet/minecraft/client/renderer/entity/state/HumanoidRenderState;)V", at = @At("TAIL"))
	private void luma$emote(HumanoidRenderState state, CallbackInfo info) {
		if (state instanceof Dressed dressed) {
			EmotePose emote = dressed.luma$emote();
			if (emote != null) {
				emote.apply((HumanoidModel<?>) (Object) this);
			}
		}
	}
}
