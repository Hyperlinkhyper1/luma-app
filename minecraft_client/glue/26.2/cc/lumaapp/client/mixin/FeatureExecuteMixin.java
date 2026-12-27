package cc.lumaapp.client.mixin;

import cc.lumaapp.client.entity.Batched;
import cc.lumaapp.client.mc.EntityPass;
import java.util.List;
import net.minecraft.client.renderer.feature.FeatureFrameContext;
import net.minecraft.client.renderer.feature.RenderTypeFeatureRenderer;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

/** Draws a group's models from the graphics card, next to the ones Minecraft prepared. */
@Mixin(RenderTypeFeatureRenderer.class)
abstract class FeatureExecuteMixin {
	@Inject(method = "executeGroup", at = @At("HEAD"))
	private void luma$draw(FeatureFrameContext context, int group, List<?> submits, boolean strictlyOrdered, CallbackInfo info) {
		if (this instanceof Batched batched) {
			EntityPass.draw(batched.luma$batch(), group);
		}
	}

	@Inject(method = "finishExecute", at = @At("HEAD"))
	private void luma$finish(FeatureFrameContext context, CallbackInfo info) {
		if (this instanceof Batched batched) {
			batched.luma$batch().end();
		}
	}
}
