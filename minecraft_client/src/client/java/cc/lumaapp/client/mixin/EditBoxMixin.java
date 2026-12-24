package cc.lumaapp.client.mixin;

import cc.lumaapp.client.ui.Palette;
import cc.lumaapp.client.widget.Compact;
import cc.lumaapp.client.widget.Labels;
import com.llamalad7.mixinextras.sugar.Local;
import net.minecraft.client.gui.Font;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.components.EditBox;
import net.minecraft.network.chat.Component;
import org.jspecify.annotations.Nullable;
import org.spongepowered.asm.mixin.Final;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Shadow;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.ModifyVariable;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

/** Says what an empty field is for, also while it has focus: a screen that opens on its search box shows no hint otherwise. */
@Mixin(EditBox.class)
abstract class EditBoxMixin {
	private static final int CURSOR_WIDTH = 8;

	@Shadow
	@Final
	private Font font;
	@Shadow
	private @Nullable Component hint;
	@Shadow
	private int textX;
	@Shadow
	private int textY;

	@ModifyVariable(method = "setHint", at = @At("HEAD"), argsOnly = true)
	private Component luma$hintFont(Component text) {
		return Labels.styled(text);
	}

	@Inject(method = "extractWidgetRenderState", at = @At("RETURN"))
	private void luma$hint(CallbackInfo info, @Local(argsOnly = true) GuiGraphicsExtractor graphics) {
		EditBox self = (EditBox) (Object) this;
		if (Compact.cards() && hint != null && self.isVisible() && self.canConsumeInput() && self.getValue().isEmpty()) {
			graphics.text(font, hint, textX + CURSOR_WIDTH, textY, Palette.TEXT_MUTED, false);
		}
	}
}
