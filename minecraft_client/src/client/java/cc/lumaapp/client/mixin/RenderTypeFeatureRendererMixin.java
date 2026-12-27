package cc.lumaapp.client.mixin;

import cc.lumaapp.client.entity.Batched;
import java.util.List;
import net.minecraft.client.renderer.feature.FeatureFrameContext;
import net.minecraft.client.renderer.feature.RenderTypeFeatureRenderer;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(RenderTypeFeatureRenderer.class)
abstract class RenderTypeFeatureRendererMixin {
	@Inject(method = "prepareGroup", at = @At("HEAD"))
	private void luma$beginGroup(FeatureFrameContext context, List<?> submits, boolean strictlyOrdered, CallbackInfo info) {
		if (this instanceof Batched batched) {
			batched.luma$batch().beginGroup(strictlyOrdered);
		}
	}
}
