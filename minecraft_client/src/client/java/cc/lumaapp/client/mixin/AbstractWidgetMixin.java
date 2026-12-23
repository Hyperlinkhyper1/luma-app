package cc.lumaapp.client.mixin;

import cc.lumaapp.client.widget.Labels;
import net.minecraft.client.gui.ActiveTextCollector;
import net.minecraft.client.gui.components.AbstractWidget;
import net.minecraft.network.chat.Component;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(AbstractWidget.class)
abstract class AbstractWidgetMixin {
	@Inject(method = "extractScrollingStringOverContents", at = @At("HEAD"), cancellable = true)
	private void luma$label(ActiveTextCollector output, Component message, int margin, CallbackInfo info) {
		if (Labels.draw((AbstractWidget) (Object) this, output, message, margin)) {
			info.cancel();
		}
	}
}
