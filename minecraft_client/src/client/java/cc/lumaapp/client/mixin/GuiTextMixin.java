package cc.lumaapp.client.mixin;

import cc.lumaapp.client.ui.Palette;
import cc.lumaapp.client.widget.Compact;
import cc.lumaapp.client.widget.Labels;
import com.llamalad7.mixinextras.injector.ModifyReturnValue;
import net.minecraft.client.gui.Font;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.network.chat.Component;
import net.minecraft.util.FormattedCharSequence;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.ModifyVariable;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

/** Text that lists write themselves, rather than through a widget. */
@Mixin(GuiGraphicsExtractor.class)
abstract class GuiTextMixin {
	@ModifyVariable(
		method = "text(Lnet/minecraft/client/gui/Font;Lnet/minecraft/util/FormattedCharSequence;IIIZ)V",
		at = @At("HEAD"), argsOnly = true
	)
	private FormattedCharSequence luma$row(FormattedCharSequence text) {
		return Labels.row(text);
	}

	/** The game's grey is hard to read on luma's dark panels. */
	@ModifyVariable(
		method = "text(Lnet/minecraft/client/gui/Font;Lnet/minecraft/util/FormattedCharSequence;IIIZ)V",
		at = @At("HEAD"), argsOnly = true, ordinal = 2
	)
	private int luma$rowColor(int color) {
		return Labels.inList() && color == 0xFF808080 ? Palette.TEXT_SECONDARY : color;
	}

	@ModifyVariable(
		method = "centeredText(Lnet/minecraft/client/gui/Font;Lnet/minecraft/util/FormattedCharSequence;III)V",
		at = @At("HEAD"), argsOnly = true
	)
	private FormattedCharSequence luma$centeredRow(FormattedCharSequence text) {
		return Labels.row(text);
	}

	@ModifyVariable(
		method = "centeredText(Lnet/minecraft/client/gui/Font;Lnet/minecraft/network/chat/Component;III)V",
		at = @At("HEAD"), argsOnly = true
	)
	private Component luma$centeredRow(Component text) {
		return Labels.inList() ? Labels.styled(text) : text;
	}

	/** Tips may stick out of a panel, up to the edge of the window. */
	@ModifyReturnValue(method = "guiWidth", at = @At("RETURN"))
	private int luma$widthFromPanel(int width) {
		return width - Compact.drawnLeft();
	}

	@ModifyReturnValue(method = "guiHeight", at = @At("RETURN"))
	private int luma$heightFromPanel(int height) {
		return height - Compact.drawnTop();
	}

	/** The mouse is measured from the panel, but what is cut off from the window. */
	@ModifyVariable(method = "containsPointInScissor", at = @At("HEAD"), argsOnly = true, ordinal = 0)
	private int luma$xInWindow(int x) {
		return x + Compact.drawnLeft();
	}

	@ModifyVariable(method = "containsPointInScissor", at = @At("HEAD"), argsOnly = true, ordinal = 1)
	private int luma$yInWindow(int y) {
		return y + Compact.drawnTop();
	}

	@Inject(
		method = "centeredText(Lnet/minecraft/client/gui/Font;Ljava/lang/String;III)V",
		at = @At("HEAD"), cancellable = true
	)
	private void luma$centeredRow(Font font, String text, int x, int y, int color, CallbackInfo info) {
		if (Labels.inList()) {
			((GuiGraphicsExtractor) (Object) this).centeredText(font, Component.literal(text), x, y, color);
			info.cancel();
		}
	}
}
