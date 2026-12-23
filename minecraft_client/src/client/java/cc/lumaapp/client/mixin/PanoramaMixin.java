package cc.lumaapp.client.mixin;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.menu.Backdrop;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.renderer.Panorama;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

/** Puts luma's village behind the game's own screens, in place of the panorama. */
@Mixin(Panorama.class)
abstract class PanoramaMixin {
	@Inject(method = "extractRenderState", at = @At("HEAD"), cancellable = true)
	private void luma$backdrop(GuiGraphicsExtractor graphics, int width, int height, CallbackInfo info) {
		if (LumaClient.usesOwnMenu()) {
			Backdrop.behindScreen(graphics);
			info.cancel();
		}
	}
}
