package cc.lumaapp.client.mixin;

import cc.lumaapp.client.widget.Labels;
import net.minecraft.client.gui.Font;
import net.minecraft.client.gui.components.StringWidget;
import net.minecraft.network.chat.Component;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.ModifyVariable;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(StringWidget.class)
abstract class StringWidgetMixin {
	/** This constructor measures the text before it hands it on. */
	@ModifyVariable(
		method = "<init>(Lnet/minecraft/network/chat/Component;Lnet/minecraft/client/gui/Font;)V",
		at = @At("HEAD"), argsOnly = true
	)
	private static Component luma$font(Component message) {
		return Labels.styled(message);
	}

	/** Screens that measured the text themselves did so in the game's font, which can be too narrow. */
	@Inject(
		method = "<init>(IIIILnet/minecraft/network/chat/Component;Lnet/minecraft/client/gui/Font;)V",
		at = @At("RETURN")
	)
	private void luma$room(int x, int y, int width, int height, Component message, Font font, CallbackInfo info) {
		StringWidget self = (StringWidget) (Object) this;
		int needed = font.width(self.getMessage());
		if (needed > width && font.width(message) <= width) {
			self.setWidth(needed);
			self.setX(x - (needed - width) / 2);
		}
	}
}
