package cc.lumaapp.client.mixin;

import cc.lumaapp.client.widget.Labels;
import net.minecraft.client.gui.components.AbstractStringWidget;
import net.minecraft.network.chat.Component;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.ModifyVariable;

/** Titles and loose text on screens. The font is set early, so that they are measured in it too. */
@Mixin(AbstractStringWidget.class)
abstract class AbstractStringWidgetMixin {
	@ModifyVariable(method = "<init>", at = @At("HEAD"), argsOnly = true)
	private static Component luma$font(Component message) {
		return Labels.styled(message);
	}

	@ModifyVariable(method = "setMessage", at = @At("HEAD"), argsOnly = true)
	private Component luma$newFont(Component message) {
		return Labels.styled(message);
	}
}
