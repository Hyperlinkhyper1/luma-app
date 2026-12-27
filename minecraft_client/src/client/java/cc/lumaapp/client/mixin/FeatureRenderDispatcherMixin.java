package cc.lumaapp.client.mixin;

import cc.lumaapp.client.entity.Batched;
import cc.lumaapp.client.entity.EntityBatch;
import net.minecraft.client.renderer.SubmitNodeStorage;
import net.minecraft.client.renderer.feature.FeatureFrameContext;
import net.minecraft.client.renderer.feature.FeatureRenderDispatcher;
import net.minecraft.client.renderer.feature.FeatureRendererMap;
import net.minecraft.client.renderer.feature.ModelFeatureRenderer;
import org.spongepowered.asm.mixin.Final;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Shadow;
import org.spongepowered.asm.mixin.Unique;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

/** Tells the batch of entity models when a frame's models are known and when they have to be sent. */
@Mixin(FeatureRenderDispatcher.class)
abstract class FeatureRenderDispatcherMixin {
	@Shadow
	@Final
	private FeatureRendererMap featureRenderers;
	@Shadow
	@Final
	private FeatureRenderDispatcher.PreparedFrame preparedFrame;

	@Unique
	private EntityBatch luma$batch() {
		return ((Batched) featureRenderers.getOrThrow(ModelFeatureRenderer.TYPE)).luma$batch();
	}

	@Inject(method = "prepareFrameWithContext", at = @At(value = "INVOKE", shift = At.Shift.AFTER,
		target = "Lnet/minecraft/client/renderer/SubmitNodeStorage;drainPhases(Ljava/util/function/Consumer;)V"))
	private void luma$begin(FeatureFrameContext context, SubmitNodeStorage submits,
		CallbackInfoReturnable<FeatureRenderDispatcher.PreparedFrame> info) {
		luma$batch().begin(preparedFrame.allSubmits);
	}

	@Inject(method = "prepareFrameWithContext", at = @At(value = "INVOKE",
		target = "Lnet/minecraft/client/renderer/StagedVertexBuffer;upload()V"))
	private void luma$upload(FeatureFrameContext context, SubmitNodeStorage submits,
		CallbackInfoReturnable<FeatureRenderDispatcher.PreparedFrame> info) {
		luma$batch().upload();
	}
}
