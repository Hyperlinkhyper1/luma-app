package cc.lumaapp.client.mixin;

import cc.lumaapp.client.widget.Compact;
import net.minecraft.client.Minecraft;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.ModifyArg;

@Mixin(Minecraft.class)
abstract class MinecraftMixin {
	@ModifyArg(method = "resizeGui", at = @At(value = "INVOKE", target = "Lcom/mojang/blaze3d/platform/Window;setGuiScale(I)V"))
	private int luma$menuScale(int scale) {
		Minecraft self = (Minecraft) (Object) this;
		return Compact.scale(self.gui != null ? self.gui.screen() : null, scale);
	}
}
