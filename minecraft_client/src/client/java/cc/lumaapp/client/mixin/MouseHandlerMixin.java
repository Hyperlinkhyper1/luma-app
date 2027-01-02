package cc.lumaapp.client.mixin;

import cc.lumaapp.client.hud.Clicks;
import cc.lumaapp.client.hud.SongPlayer;
import cc.lumaapp.client.hud.Zoom;
import cc.lumaapp.client.mc.Game;
import cc.lumaapp.client.widget.Compact;
import com.llamalad7.mixinextras.injector.ModifyReturnValue;
import com.mojang.blaze3d.platform.Window;
import net.minecraft.client.Minecraft;
import net.minecraft.client.MouseHandler;
import net.minecraft.client.gui.screens.ChatScreen;
import net.minecraft.client.input.MouseButtonInfo;
import org.spongepowered.asm.mixin.Final;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Shadow;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.ModifyVariable;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(MouseHandler.class)
abstract class MouseHandlerMixin {
	@Shadow
	@Final
	private Minecraft minecraft;

	@Inject(method = "onButton", at = @At("HEAD"))
	private void luma$countClick(long handle, MouseButtonInfo button, int action, CallbackInfo info) {
		if (action == 1 && minecraft.gui.screen() == null && (Game.isLeft(button.button()) || Game.isRight(button.button()))) {
			Clicks.add(Game.isLeft(button.button()));
		}
	}

	/** The buttons of the song in the overlay, while the chat has the mouse free. */
	@Inject(method = "onButton", at = @At("HEAD"), cancellable = true)
	private void luma$pressSong(long handle, MouseButtonInfo button, int action, CallbackInfo info) {
		if (action == 1 && Game.isLeft(button.button()) && minecraft.gui.screen() instanceof ChatScreen && SongPlayer.click()) {
			info.cancel();
		}
	}

	@Inject(method = "onScroll", at = @At("HEAD"), cancellable = true)
	private void luma$zoomFurther(long handle, double x, double y, CallbackInfo info) {
		if (Zoom.held() && minecraft.gui.screen() == null && y != 0) {
			Zoom.scroll(y);
			info.cancel();
		}
	}

	/** Screens in a panel measure from its corner. */
	@ModifyReturnValue(method = "getScaledXPos(Lcom/mojang/blaze3d/platform/Window;)D", at = @At("RETURN"))
	private double luma$xInPanel(double x, Window window) {
		return x - Compact.left();
	}

	@ModifyReturnValue(method = "getScaledYPos(Lcom/mojang/blaze3d/platform/Window;)D", at = @At("RETURN"))
	private double luma$yInPanel(double y, Window window) {
		return y - Compact.top();
	}

	/** Slows the mouse down by as much as the picture is enlarged. */
	@ModifyVariable(method = "turnPlayer", at = @At("STORE"), ordinal = 2)
	private double luma$steadyZoom(double sensitivity) {
		return sensitivity / Zoom.current();
	}
}
