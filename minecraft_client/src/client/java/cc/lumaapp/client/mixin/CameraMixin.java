package cc.lumaapp.client.mixin;

import cc.lumaapp.client.hud.Zoom;
import cc.lumaapp.client.studio.Studio;
import net.minecraft.client.Camera;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

@Mixin(Camera.class)
abstract class CameraMixin {
	@Inject(method = "calculateFov", at = @At("RETURN"), cancellable = true)
	private void luma$zoom(float partialTicks, CallbackInfoReturnable<Float> info) {
		if (Studio.isOpen()) {
			info.setReturnValue(Studio.fov());
			return;
		}
		float amount = Zoom.amount();
		if (amount != 1.0F) {
			info.setReturnValue(info.getReturnValue() / amount);
		}
	}
}
