package cc.lumaapp.client.mixin;

import cc.lumaapp.client.studio.Studio;
import com.llamalad7.mixinextras.sugar.Local;
import net.minecraft.client.Minecraft;
import net.minecraft.client.renderer.entity.EntityRenderDispatcher;
import net.minecraft.world.entity.Entity;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

/** The studio opens where the player stood, which is inside the head of whoever stands in for them. */
@Mixin(EntityRenderDispatcher.class)
abstract class StudioEntitiesMixin {
	@Inject(method = "shouldRender", at = @At("HEAD"), cancellable = true)
	private void luma$notAroundTheCamera(CallbackInfoReturnable<Boolean> info, @Local(argsOnly = true) Entity entity) {
		if (Studio.isOpen() && entity.getBoundingBox().inflate(0.4).contains(Minecraft.getInstance().gameRenderer.mainCamera().position())) {
			info.setReturnValue(false);
		}
	}
}
