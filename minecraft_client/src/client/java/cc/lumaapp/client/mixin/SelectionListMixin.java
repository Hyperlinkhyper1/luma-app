package cc.lumaapp.client.mixin;

import cc.lumaapp.client.widget.Compact;
import cc.lumaapp.client.widget.Labels;
import cc.lumaapp.client.widget.Skin;
import com.llamalad7.mixinextras.sugar.Local;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.components.AbstractSelectionList;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Shadow;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(AbstractSelectionList.class)
abstract class SelectionListMixin {
	@Shadow
	private AbstractSelectionList.Entry<?> hovered;

	@Inject(method = "extractListItems", at = @At("HEAD"))
	private void luma$rowsStart(CallbackInfo info) {
		Labels.listRows(true);
	}

	@Inject(method = "extractListItems", at = @At("RETURN"))
	private void luma$rowsEnd(CallbackInfo info) {
		Labels.listRows(false);
	}

	@Inject(method = "extractItem", at = @At("HEAD"))
	private void luma$card(
		CallbackInfo info, @Local(argsOnly = true) GuiGraphicsExtractor graphics, @Local(argsOnly = true) AbstractSelectionList.Entry<?> entry
	) {
		if (Compact.isCard(entry)) {
			int gap = Compact.cardGap();
			Skin.card(graphics, entry.getX(), entry.getY() + gap, entry.getWidth(), entry.getHeight() - gap * 2, hovered == entry);
		}
	}

	@Inject(method = "extractSelection", at = @At("HEAD"), cancellable = true)
	private void luma$selection(
		GuiGraphicsExtractor graphics, AbstractSelectionList.Entry<?> entry, int outline, CallbackInfo info
	) {
		int gap = Compact.isCard(entry) ? Compact.cardGap() : 0;
		if (Skin.selection(graphics, entry.getX(), entry.getY() + gap, entry.getWidth(), entry.getHeight() - gap * 2, outline == -1)) {
			info.cancel();
		}
	}
}
