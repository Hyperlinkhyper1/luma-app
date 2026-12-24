package cc.lumaapp.client.mixin;

import cc.lumaapp.client.widget.Compact;
import com.llamalad7.mixinextras.injector.ModifyReturnValue;
import net.minecraft.client.gui.screens.multiplayer.ServerSelectionList;
import net.minecraft.client.gui.screens.worldselection.WorldSelectionList;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.ModifyArg;

/** The lists of worlds and servers use the width of their panel. */
@Mixin({WorldSelectionList.class, ServerSelectionList.class})
abstract class CardListMixin {
	@ModifyArg(
		method = "<init>",
		at = @At(
			value = "INVOKE",
			target = "Lnet/minecraft/client/gui/components/ObjectSelectionList;<init>(Lnet/minecraft/client/Minecraft;IIII)V"
		),
		index = 4
	)
	private static int luma$rowHeight(int height) {
		return Compact.rowHeight(height);
	}

	@ModifyReturnValue(method = "getRowWidth", at = @At("RETURN"))
	private int luma$rowWidth(int width) {
		return Compact.rowWidth(width);
	}
}
