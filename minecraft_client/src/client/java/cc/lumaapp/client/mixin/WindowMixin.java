package cc.lumaapp.client.mixin;

import cc.lumaapp.client.widget.Compact;
import com.mojang.blaze3d.platform.Window;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.ModifyVariable;

/** Prevents other mods from resetting a compact panel's GUI scale back to the player's option. */
@Mixin(Window.class)
abstract class WindowMixin {
	@ModifyVariable(method = "setGuiScale", at = @At("HEAD"), argsOnly = true)
	private int luma$keepMenuScale(int scale) {
		return Compact.keepScale((Window) (Object) this, scale);
	}
}
