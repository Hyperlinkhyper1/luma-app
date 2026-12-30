package cc.lumaapp.client.mixin;

import cc.lumaapp.client.studio.Studio;
import net.minecraft.world.level.biome.BiomeManager;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

@Mixin(BiomeManager.class)
abstract class BiomeManagerMixin {
	@Inject(method = "obfuscateSeed", at = @At("HEAD"), cancellable = true)
	private static void luma$capturedSeed(long seed, CallbackInfoReturnable<Long> info) {
		Long captured = Studio.biomeSeed(seed);
		if (captured != null) {
			info.setReturnValue(captured);
		}
	}
}
