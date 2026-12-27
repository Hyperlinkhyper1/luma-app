package cc.lumaapp.client.mixin;

import cc.lumaapp.client.entity.Batched;
import cc.lumaapp.client.entity.EntityBatch;
import net.minecraft.client.renderer.feature.ModelFeatureRenderer;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Unique;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

/** Leaves out the models that the graphics card draws by itself. */
@Mixin(ModelFeatureRenderer.class)
abstract class ModelFeatureRendererMixin implements Batched {
	@Unique
	private final EntityBatch luma$batch = new EntityBatch();

	@Override
	public EntityBatch luma$batch() {
		return luma$batch;
	}

	@Inject(method = "prepareModel", at = @At("HEAD"), cancellable = true)
	private void luma$take(ModelFeatureRenderer.Submit<?> submit, CallbackInfo info) {
		if (luma$batch.take(submit)) {
			info.cancel();
		}
	}
}
