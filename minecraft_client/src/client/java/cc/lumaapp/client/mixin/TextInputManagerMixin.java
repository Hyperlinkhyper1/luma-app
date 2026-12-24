package cc.lumaapp.client.mixin;

import cc.lumaapp.client.widget.Compact;
import com.mojang.blaze3d.platform.TextInputManager;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.ModifyVariable;

/** Keeps the system's window for composing characters next to a text field in a panel. */
@Mixin(TextInputManager.class)
abstract class TextInputManagerMixin {
	@ModifyVariable(method = "setTextInputArea", at = @At("HEAD"), argsOnly = true, ordinal = 0)
	private int luma$left(int x) {
		return x + Compact.drawnLeft();
	}

	@ModifyVariable(method = "setTextInputArea", at = @At("HEAD"), argsOnly = true, ordinal = 1)
	private int luma$top(int y) {
		return y + Compact.drawnTop();
	}

	@ModifyVariable(method = "setTextInputArea", at = @At("HEAD"), argsOnly = true, ordinal = 2)
	private int luma$right(int x) {
		return x + Compact.drawnLeft();
	}

	@ModifyVariable(method = "setTextInputArea", at = @At("HEAD"), argsOnly = true, ordinal = 3)
	private int luma$bottom(int y) {
		return y + Compact.drawnTop();
	}
}
