package cc.lumaapp.client.mixin;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.hud.HudOverlay;
import net.minecraft.client.DeltaTracker;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.Hud;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(Hud.class)
abstract class HudMixin {
	@Inject(method = "extractRenderState", at = @At("TAIL"))
	private void luma$hud(GuiGraphicsExtractor graphics, DeltaTracker time, CallbackInfo info) {
		LumaClient.inGameFrame(Minecraft.getInstance());
		HudOverlay.draw(graphics);
	}
}
