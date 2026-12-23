package cc.lumaapp.client.mixin;

import cc.lumaapp.client.wardrobe.Emotes;
import net.minecraft.client.Camera;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.ModifyArg;

/** Lets the camera look at the player from wherever the emote has it. */
@Mixin(Camera.class)
abstract class EmoteCameraMixin {
	@ModifyArg(method = "alignWithEntity", at = @At(value = "INVOKE", target = "Lnet/minecraft/client/Camera;setRotation(FF)V"), index = 0)
	private float luma$emoteYaw(float yaw) {
		return Emotes.steers() ? Emotes.yaw() : yaw;
	}

	@ModifyArg(method = "alignWithEntity", at = @At(value = "INVOKE", target = "Lnet/minecraft/client/Camera;setRotation(FF)V"), index = 1)
	private float luma$emotePitch(float pitch) {
		return Emotes.steers() ? Emotes.pitch() : pitch;
	}
}
