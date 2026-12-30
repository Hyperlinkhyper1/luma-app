package cc.lumaapp.client.mixin;

import cc.lumaapp.client.studio.StudioRender;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Pseudo;
import org.spongepowered.asm.mixin.Unique;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

/** Holds the waves and leaves of a shader pack still while the frames of one picture are drawn. */
@Pseudo
@Mixin(targets = "net.irisshaders.iris.uniforms.SystemTimeUniforms$Timer", remap = false)
abstract class IrisTimerMixin {
	@Unique
	private float luma$held = -1;

	@Inject(method = "getFrameTimeCounter", at = @At("RETURN"), cancellable = true, require = 0)
	private void luma$hold(CallbackInfoReturnable<Float> info) {
		if (!StudioRender.running()) {
			luma$held = -1;
			return;
		}
		if (luma$held < 0) {
			luma$held = info.getReturnValue();
		}
		info.setReturnValue(luma$held);
	}
}
