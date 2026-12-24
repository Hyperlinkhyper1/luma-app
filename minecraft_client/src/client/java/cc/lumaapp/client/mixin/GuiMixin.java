package cc.lumaapp.client.mixin;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.menu.LumaTitleScreen;
import cc.lumaapp.client.widget.Compact;
import com.llamalad7.mixinextras.injector.ModifyExpressionValue;
import net.minecraft.client.gui.Gui;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.gui.screens.TitleScreen;
import org.jspecify.annotations.Nullable;
import org.objectweb.asm.Opcodes;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.ModifyVariable;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

/** Puts luma's main menu wherever the game would open its own. */
@Mixin(Gui.class)
abstract class GuiMixin {
	@ModifyVariable(method = "setScreen", at = @At("HEAD"), argsOnly = true)
	private @Nullable Screen luma$mainMenu(@Nullable Screen next) {
		return LumaClient.replaceScreen(next);
	}

	@Inject(
		method = "setScreen",
		at = @At(value = "FIELD", target = "Lnet/minecraft/client/gui/Gui;screen:Lnet/minecraft/client/gui/screens/Screen;", opcode = Opcodes.PUTFIELD, shift = At.Shift.AFTER)
	)
	private void luma$menuScale(CallbackInfo info) {
		Compact.opening(((Gui) (Object) this).screen());
	}

	@ModifyExpressionValue(
		method = "setScreen",
		at = @At(value = "NEW", target = "()Lnet/minecraft/client/gui/screens/TitleScreen;")
	)
	private TitleScreen luma$mainMenuWithoutWorld(TitleScreen vanilla) {
		return LumaClient.usesOwnMenu() ? new LumaTitleScreen() : vanilla;
	}
}
