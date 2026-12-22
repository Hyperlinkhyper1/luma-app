package cc.lumaapp.client.mixin;

import cc.lumaapp.client.scene.SceneRenderer;
import cc.lumaapp.client.scene.SceneState;
import net.minecraft.client.gui.render.GuiRenderer;
import net.minecraft.client.renderer.feature.FeatureRenderDispatcher;
import net.minecraft.client.renderer.state.gui.GuiRenderState;
import net.minecraft.client.renderer.state.gui.pip.PictureInPictureRenderState;
import org.spongepowered.asm.mixin.Final;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Shadow;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(GuiRenderer.class)
abstract class GuiRendererMixin {
	@Shadow
	@Final
	private GuiRenderState renderState;

	@Shadow
	@Final
	private FeatureRenderDispatcher featureRenderDispatcher;

	@Inject(method = "preparePictureInPictureState", at = @At("HEAD"), cancellable = true)
	private void luma$scene(PictureInPictureRenderState state, int guiScale, CallbackInfo info) {
		if (state instanceof SceneState scene) {
			SceneRenderer.INSTANCE.draw(scene, renderState, featureRenderDispatcher, guiScale);
			info.cancel();
		}
	}
}
