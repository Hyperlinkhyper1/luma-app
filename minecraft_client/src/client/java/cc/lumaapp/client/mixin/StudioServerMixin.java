package cc.lumaapp.client.mixin;

import cc.lumaapp.client.studio.Studio;
import net.minecraft.client.server.IntegratedServer;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

@Mixin(IntegratedServer.class)
abstract class StudioServerMixin {
	@Inject(method = "initServer", at = @At("TAIL"))
	private void luma$standStill(CallbackInfoReturnable<Boolean> info) {
		Studio.serverStarted((IntegratedServer) (Object) this);
	}
}
