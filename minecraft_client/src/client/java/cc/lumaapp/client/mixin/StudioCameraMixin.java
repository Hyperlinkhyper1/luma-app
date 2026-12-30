package cc.lumaapp.client.mixin;

import cc.lumaapp.client.studio.StudioRender;
import com.llamalad7.mixinextras.sugar.Local;
import net.minecraft.client.Camera;
import net.minecraft.client.renderer.state.level.CameraRenderState;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(Camera.class)
abstract class StudioCameraMixin {
	@Inject(method = "extractRenderState", at = @At("TAIL"))
	private void luma$shift(CallbackInfo info, @Local(argsOnly = true) CameraRenderState state) {
		StudioRender.shift(state.projectionMatrix);
	}
}
