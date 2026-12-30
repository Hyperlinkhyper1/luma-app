package cc.lumaapp.client.mixin;

import cc.lumaapp.client.studio.Studio;
import net.minecraft.server.network.PlayerChunkSender;
import net.minecraft.world.level.chunk.LevelChunk;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(PlayerChunkSender.class)
abstract class StudioChunksMixin {
	@Inject(method = "markChunkPendingToSend", at = @At("HEAD"), cancellable = true)
	private void luma$onlyCaptured(LevelChunk chunk, CallbackInfo info) {
		if (Studio.hides(chunk.getLevel(), chunk.getPos())) {
			info.cancel();
		}
	}
}
