package cc.lumaapp.client.test.mixin;

import cc.lumaapp.client.test.EntityBenchmark;
import net.minecraft.client.Minecraft;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(Minecraft.class)
abstract class FrameMixin {
	@Inject(method = "renderFrame", at = @At("HEAD"))
	private void luma$frame(boolean advanceGameTime, CallbackInfo info) {
		EntityBenchmark.frame((Minecraft) (Object) this);
	}
}
