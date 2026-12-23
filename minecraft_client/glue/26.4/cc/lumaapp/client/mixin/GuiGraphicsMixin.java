package cc.lumaapp.client.mixin;

import cc.lumaapp.client.widget.Skin;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.GuiPipeline;
import net.minecraft.resources.Identifier;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(GuiGraphicsExtractor.class)
abstract class GuiGraphicsMixin {
	@Inject(
		method = "blitSprite(Lnet/minecraft/client/gui/GuiPipeline;Lnet/minecraft/resources/Identifier;IIIII)V",
		at = @At("HEAD"), cancellable = true
	)
	private void luma$widget(GuiPipeline pipeline, Identifier sprite, int x, int y, int w, int h, int color, CallbackInfo info) {
		if (Skin.sprite((GuiGraphicsExtractor) (Object) this, sprite, x, y, w, h, color)) {
			info.cancel();
		}
	}

	@Inject(
		method = "blit(Lnet/minecraft/client/gui/GuiPipeline;Lnet/minecraft/resources/Identifier;IIFFIIIIIII)V",
		at = @At("HEAD"), cancellable = true
	)
	private void luma$separator(
		GuiPipeline pipeline, Identifier texture, int x, int y, float u, float v, int w, int h,
		int sourceWidth, int sourceHeight, int textureWidth, int textureHeight, int color, CallbackInfo info
	) {
		if (Skin.separator((GuiGraphicsExtractor) (Object) this, texture, x, y, w, h)) {
			info.cancel();
		}
	}
}
