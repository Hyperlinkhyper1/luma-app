package cc.lumaapp.client.mixin;

import cc.lumaapp.client.widget.Compact;
import net.minecraft.client.gui.screens.multiplayer.ServerSelectionList;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.Constant;
import org.spongepowered.asm.mixin.injection.ModifyConstant;

/** The room between a server's picture and its text, the same as for worlds. */
@Mixin({ServerSelectionList.OnlineServerEntry.class, ServerSelectionList.NetworkServerEntry.class})
abstract class ServerEntryMixin {
	@ModifyConstant(method = "extractContent", constant = @Constant(intValue = 3))
	private int luma$textGap(int gap) {
		return Compact.cards() ? gap + 4 : gap;
	}
}
