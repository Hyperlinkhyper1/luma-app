package cc.lumaapp.client.mixin;

import cc.lumaapp.client.menu.SettingsScreen;
import net.minecraft.client.KeyboardHandler;
import net.minecraft.client.Minecraft;
import net.minecraft.client.input.KeyEvent;
import org.spongepowered.asm.mixin.Final;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Shadow;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

/** Lets a key bind take any key, also the ones the game answers to everywhere, such as F11. */
@Mixin(KeyboardHandler.class)
abstract class KeyboardHandlerMixin {
	@Shadow
	@Final
	private Minecraft minecraft;

	@Inject(method = "keyPress", at = @At("HEAD"), cancellable = true)
	private void luma$catchKey(long handle, int action, KeyEvent event, CallbackInfo info) {
		if (action == 1 && minecraft.gui.screen() instanceof SettingsScreen settings && settings.catchKey(event)) {
			info.cancel();
		}
	}
}
