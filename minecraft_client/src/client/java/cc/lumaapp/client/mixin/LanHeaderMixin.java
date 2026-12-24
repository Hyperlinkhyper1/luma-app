package cc.lumaapp.client.mixin;

import net.minecraft.client.gui.components.LoadingDotsWidget;
import net.minecraft.client.gui.screens.multiplayer.ServerSelectionList;
import org.spongepowered.asm.mixin.Final;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Shadow;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.ModifyArg;

/** Centres the line about games on the network by its width in luma's font. */
@Mixin(ServerSelectionList.LANHeader.class)
abstract class LanHeaderMixin {
	@Shadow
	@Final
	private LoadingDotsWidget loadingDotsWidget;

	@ModifyArg(
		method = "extractContent",
		at = @At(value = "INVOKE", target = "Lnet/minecraft/client/gui/components/LoadingDotsWidget;setPosition(II)V"),
		index = 0
	)
	private int luma$middle(int x) {
		return ((ServerSelectionList.LANHeader) (Object) this).getContentXMiddle() - loadingDotsWidget.getWidth() / 2;
	}
}
