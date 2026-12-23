package cc.lumaapp.client.mixin;

import cc.lumaapp.client.wardrobe.Dressed;
import cc.lumaapp.client.wardrobe.EmotePose;
import net.minecraft.client.model.object.equipment.ElytraModel;
import net.minecraft.client.renderer.entity.state.HumanoidRenderState;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Unique;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(ElytraModel.class)
abstract class ElytraModelMixin {
	/** How far behind the player the game draws it. */
	@Unique
	private static final float luma$BEHIND = 2;

	@Inject(method = "setupAnim(Lnet/minecraft/client/renderer/entity/state/HumanoidRenderState;)V", at = @At("TAIL"))
	private void luma$emote(HumanoidRenderState state, CallbackInfo info) {
		if (state instanceof Dressed dressed) {
			EmotePose emote = dressed.luma$emote();
			if (emote != null) {
				emote.carry(((ElytraModel) (Object) this).root(), luma$BEHIND);
			}
		}
	}
}
