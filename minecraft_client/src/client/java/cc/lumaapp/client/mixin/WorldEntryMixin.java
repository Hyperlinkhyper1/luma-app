package cc.lumaapp.client.mixin;

import cc.lumaapp.client.ui.Palette;
import cc.lumaapp.client.widget.Compact;
import com.llamalad7.mixinextras.injector.ModifyReturnValue;
import net.minecraft.client.gui.screens.worldselection.WorldSelectionList;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Constant;
import org.spongepowered.asm.mixin.injection.ModifyArg;
import org.spongepowered.asm.mixin.injection.ModifyConstant;

/** The three lines of a world, spread evenly next to its picture. */
@Mixin(WorldSelectionList.WorldListEntry.class)
abstract class WorldEntryMixin {
	@ModifyConstant(method = "<init>", constant = @Constant(intValue = 0xFF808080))
	private int luma$grey(int color) {
		return Compact.cards() ? Palette.TEXT_SECONDARY : color;
	}

	@ModifyReturnValue(method = "getTextX", at = @At("RETURN"))
	private int luma$textX(int x) {
		return Compact.cards() ? x + 4 : x;
	}

	@ModifyArg(
		method = "extractContent",
		at = @At(value = "INVOKE", target = "Lnet/minecraft/client/gui/components/StringWidget;setPosition(II)V", ordinal = 2),
		index = 1
	)
	private int luma$lastLine(int y) {
		return Compact.cards() ? y + 2 : y;
	}
}
