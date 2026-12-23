package cc.lumaapp.client.mixin;

import cc.lumaapp.client.wardrobe.Emotes;
import com.llamalad7.mixinextras.injector.v2.WrapWithCondition;
import net.minecraft.client.MouseHandler;
import net.minecraft.client.player.LocalPlayer;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;

@Mixin(MouseHandler.class)
abstract class EmoteMouseMixin {
	@WrapWithCondition(method = "turnPlayer", at = @At(value = "INVOKE", target = "Lnet/minecraft/client/player/LocalPlayer;turn(DD)V"))
	private boolean luma$turnCamera(LocalPlayer player, double x, double y) {
		return !Emotes.look(x, y);
	}
}
