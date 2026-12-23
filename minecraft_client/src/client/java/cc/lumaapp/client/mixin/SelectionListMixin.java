package cc.lumaapp.client.mixin;

import cc.lumaapp.client.widget.Labels;
import cc.lumaapp.client.widget.Skin;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.components.AbstractSelectionList;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(AbstractSelectionList.class)
abstract class SelectionListMixin {
	@Inject(method = "extractListItems", at = @At("HEAD"))
	private void luma$rowsStart(CallbackInfo info) {
		Labels.listRows(true);
	}

	@Inject(method = "extractListItems", at = @At("RETURN"))
	private void luma$rowsEnd(CallbackInfo info) {
		Labels.listRows(false);
	}

	@Inject(method = "extractSelection", at = @At("HEAD"), cancellable = true)
	private void luma$selection(
		GuiGraphicsExtractor graphics, AbstractSelectionList.Entry<?> entry, int outline, CallbackInfo info
	) {
		if (Skin.selection(graphics, entry.getX(), entry.getY(), entry.getWidth(), entry.getHeight(), outline == -1)) {
			info.cancel();
		}
	}
}
