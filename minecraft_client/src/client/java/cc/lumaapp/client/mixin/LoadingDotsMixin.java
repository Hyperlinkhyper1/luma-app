package cc.lumaapp.client.mixin;

import cc.lumaapp.client.widget.Labels;
import net.minecraft.client.gui.components.LoadingDotsWidget;
import net.minecraft.network.chat.Component;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.ModifyVariable;

@Mixin(LoadingDotsWidget.class)
abstract class LoadingDotsMixin {
	/** The widget measures its text, so it has to have its font by then. */
	@ModifyVariable(method = "<init>", at = @At("HEAD"), argsOnly = true)
	private static Component luma$font(Component message) {
		return Labels.styled(message);
	}
}
