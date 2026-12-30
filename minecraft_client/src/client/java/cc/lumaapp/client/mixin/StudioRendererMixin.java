package cc.lumaapp.client.mixin;

import cc.lumaapp.client.studio.Capturer;
import cc.lumaapp.client.studio.StudioRender;
import net.minecraft.client.renderer.GameRenderer;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

/** Lets the studio draw at its own size, and take the picture before the GUI goes over it. */
@Mixin(GameRenderer.class)
abstract class StudioRendererMixin {
	@Inject(method = "update", at = @At("HEAD"))
	private void luma$studioSize(CallbackInfo info) {
		StudioRender.beforeFrame();
	}

	@Inject(method = "render", at = @At(value = "INVOKE", target = "Lnet/minecraft/client/gui/render/GuiRenderer;render()V"))
	private void luma$studioPicture(CallbackInfo info) {
		Capturer.worldDrawn();
		StudioRender.worldDrawn();
	}
}
