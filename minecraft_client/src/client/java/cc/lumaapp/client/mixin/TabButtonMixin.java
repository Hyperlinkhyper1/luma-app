package cc.lumaapp.client.mixin;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.widget.Labels;
import net.minecraft.client.gui.ActiveTextCollector;
import net.minecraft.client.gui.components.tabs.MenuTabBar;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

/** The tabs along the top of a screen. The chosen one is a lit pill, without the game's line below it. */
@Mixin(MenuTabBar.MenuTabButton.class)
abstract class TabButtonMixin {
	@Inject(method = {"renderLabel", "extractLabel"}, at = @At("HEAD"), cancellable = true)
	private void luma$label(ActiveTextCollector output, CallbackInfo info) {
		if (Labels.tab((MenuTabBar.MenuTabButton) (Object) this, output)) {
			info.cancel();
		}
	}

	@Inject(method = {"renderMenuBackground", "renderFocusUnderline", "extractMenuBackground", "extractFocusUnderline"}, at = @At("HEAD"), cancellable = true, require = 2)
	private void luma$onlyThePill(CallbackInfo info) {
		if (ClientConfig.get().widgets) {
			info.cancel();
		}
	}
}
