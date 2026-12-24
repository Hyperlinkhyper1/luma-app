package cc.lumaapp.client.mixin;

import cc.lumaapp.client.widget.Compact;
import com.llamalad7.mixinextras.injector.ModifyReturnValue;
import net.minecraft.client.gui.components.AbstractSelectionList;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;

/** Keeps what is on a card away from its edges. The clicks on a row are measured from the same corner. */
@Mixin(AbstractSelectionList.Entry.class)
abstract class ListEntryMixin {
	@ModifyReturnValue(method = "getContentX", at = @At("RETURN"))
	private int luma$x(int x) {
		return Compact.isCard(this) ? luma$self().getX() + Compact.cardInsetX() : x;
	}

	@ModifyReturnValue(method = "getContentY", at = @At("RETURN"))
	private int luma$y(int y) {
		return Compact.isCard(this) ? luma$self().getY() + Compact.cardInsetY() : y;
	}

	@ModifyReturnValue(method = "getContentWidth", at = @At("RETURN"))
	private int luma$width(int width) {
		return Compact.isCard(this) ? luma$self().getWidth() - Compact.cardInsetX() * 2 : width;
	}

	@ModifyReturnValue(method = "getContentHeight", at = @At("RETURN"))
	private int luma$height(int height) {
		return Compact.isCard(this) ? luma$self().getHeight() - Compact.cardInsetY() * 2 : height;
	}

	private AbstractSelectionList.Entry<?> luma$self() {
		return (AbstractSelectionList.Entry<?>) (Object) this;
	}
}
