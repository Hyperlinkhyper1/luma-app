package cc.lumaapp.client.mixin;

import cc.lumaapp.client.screenshot.SizedScreenshot;
import net.minecraft.SharedConstants;
import net.minecraft.client.Minecraft;
import net.minecraft.client.Screenshot;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

/** Takes the player's screenshots at the size they chose. */
@Mixin(Screenshot.class)
abstract class ScreenshotMixin {
	@Inject(method = "grab(Lnet/minecraft/client/Minecraft;Z)V", at = @At("HEAD"), cancellable = true)
	private static void luma$sized(Minecraft minecraft, boolean panorama, CallbackInfo info) {
		if (!(panorama && SharedConstants.DEBUG_PANORAMA_SCREENSHOT) && SizedScreenshot.take(minecraft)) {
			info.cancel();
		}
	}
}
