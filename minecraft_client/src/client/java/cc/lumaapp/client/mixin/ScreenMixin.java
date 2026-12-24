package cc.lumaapp.client.mixin;

import cc.lumaapp.client.widget.Compact;
import com.llamalad7.mixinextras.injector.wrapoperation.Operation;
import com.llamalad7.mixinextras.injector.wrapoperation.WrapOperation;
import com.llamalad7.mixinextras.sugar.Local;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.screens.Screen;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.ModifyVariable;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

/** Lays the screens that {@link Compact} shows out in their panel, and draws them there. */
@Mixin(Screen.class)
abstract class ScreenMixin {
	@ModifyVariable(method = {"init(II)V", "resize"}, at = @At("HEAD"), argsOnly = true, ordinal = 0)
	private int luma$width(int width) {
		return Compact.width((Screen) (Object) this, width);
	}

	@ModifyVariable(method = {"init(II)V", "resize"}, at = @At("HEAD"), argsOnly = true, ordinal = 1)
	private int luma$height(int height) {
		return Compact.height((Screen) (Object) this, height);
	}

	@Inject(method = "extractRenderStateWithTooltipAndSubtitles", at = @At("HEAD"))
	private void luma$background(CallbackInfo info, @Local(argsOnly = true) GuiGraphicsExtractor graphics) {
		Compact.beforeBackground((Screen) (Object) this, graphics);
	}

	@Inject(
		method = "extractRenderStateWithTooltipAndSubtitles",
		at = @At(value = "INVOKE", target = "Lnet/minecraft/client/gui/GuiGraphicsExtractor;nextStratum()V", ordinal = 1)
	)
	private void luma$intoPanel(CallbackInfo info, @Local(argsOnly = true) GuiGraphicsExtractor graphics) {
		Compact.afterBackground((Screen) (Object) this, graphics);
	}

	@Inject(
		method = "extractRenderStateWithTooltipAndSubtitles",
		at = @At(value = "INVOKE", target = "Lnet/minecraft/client/gui/GuiGraphicsExtractor;extractDeferredElements")
	)
	private void luma$tips(CallbackInfo info, @Local(argsOnly = true) GuiGraphicsExtractor graphics) {
		Compact.beforeTips(graphics);
	}

	@Inject(method = "extractRenderStateWithTooltipAndSubtitles", at = @At("RETURN"))
	private void luma$outOfPanel(CallbackInfo info, @Local(argsOnly = true) GuiGraphicsExtractor graphics) {
		Compact.afterScreen(graphics);
	}

	/** The panel is dark enough, so nothing darkens the rest of the window. */
	@WrapOperation(
		method = "extractBackground",
		at = @At(
			value = "INVOKE",
			target = "Lnet/minecraft/client/gui/screens/Screen;extractMenuBackground(Lnet/minecraft/client/gui/GuiGraphicsExtractor;)V"
		)
	)
	private void luma$noDarkening(Screen self, GuiGraphicsExtractor graphics, Operation<Void> original) {
		if (!Compact.shows(self)) {
			original.call(self, graphics);
		}
	}
}
