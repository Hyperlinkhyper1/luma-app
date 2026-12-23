package cc.lumaapp.client.mixin;

import cc.lumaapp.client.widget.Labels;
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
