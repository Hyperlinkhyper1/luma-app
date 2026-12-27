package cc.lumaapp.client.mc;
import cc.lumaapp.client.entity.EntityBatch;
import com.mojang.blaze3d.PrimitiveTopology;
import com.mojang.blaze3d.pipeline.RenderPipeline;
import com.mojang.blaze3d.pipeline.RenderTarget;
import com.mojang.blaze3d.systems.RenderPass;
import com.mojang.blaze3d.systems.RenderSystem;
import com.mojang.blaze3d.systems.ScissorState;
import com.mojang.blaze3d.textures.GpuTextureView;
import java.util.List;
import java.util.Optional;
import java.util.OptionalDouble;
import net.minecraft.client.renderer.feature.ModelFeatureRenderer;
import net.minecraft.client.renderer.rendertype.OutputTarget;
import net.minecraft.client.renderer.rendertype.PreparedRenderType;
import net.minecraft.resources.Identifier;
import org.jspecify.annotations.Nullable;

/** The draw calls for entity models that the graphics card works out by itself. */
public final class EntityPass {
	private EntityPass() {
	}

	public static @Nullable RenderPipeline pipeline(PreparedRenderType type) {
		return type.pipeline();
	}

	public static Identifier vertexShader(RenderPipeline pipeline) {
		return pipeline.getVertexShader();
	}

	public static Identifier fragmentShader(RenderPipeline pipeline) {
		return pipeline.getFragmentShader();
	}

	public static void copyColorTargets(RenderPipeline from, RenderPipeline.Builder to) {
		var targets = from.getColorTargetStates();
		for (int i = 0; i < targets.length; i++) {
			if (targets[i] != null) {
				to.withColorTargetState(i, targets[i]);
			}
		}
	}

	/** Where the model's texture is in its atlas: the corner, then the size. */
	public static void uv(ModelFeatureRenderer.Submit<?> submit, float[] uv) {
		var sprite = submit.sprite();
		uv[0] = sprite != null ? sprite.getU(0) : 0;
		uv[1] = sprite != null ? sprite.getV(0) : 0;
		uv[2] = sprite != null ? sprite.getU(1) - uv[0] : 1;
		uv[3] = sprite != null ? sprite.getV(1) - uv[1] : 1;
	}

	/** Minecraft opens a render pass per draw. Here, draws into the same target share one. */
	public static void draw(EntityBatch batch, int group) {
		List<EntityBatch.Draw> draws = batch.draws(group);
		int i = 0;
		while (i < draws.size()) {
			OutputTarget output = draws.get(i).type.outputTarget();
			RenderTarget target = output.getRenderTarget();
			GpuTextureView color = RenderSystem.outputColorTextureOverride != null
				? RenderSystem.outputColorTextureOverride : target.getColorTextureView();
			GpuTextureView depth = !target.useDepth ? null : RenderSystem.outputDepthTextureOverride != null
				? RenderSystem.outputDepthTextureOverride : target.getDepthTextureView();
			try (RenderPass pass = RenderSystem.getDevice().createCommandEncoder()
				.createRenderPass(() -> "luma entities", color, Optional.empty(), depth, OptionalDouble.empty())) {
				for (; i < draws.size() && draws.get(i).type.outputTarget() == output; i++) {
					draw(batch, draws.get(i), pass);
				}
			}
		}
	}

	private static void draw(EntityBatch batch, EntityBatch.Draw draw, RenderPass pass) {
		pass.setPipeline(draw.pipeline);
		ScissorState scissor = draw.type.scissorState();
		if (scissor.enabled()) {
			pass.enableScissor(scissor.x(), scissor.y(), scissor.width(), scissor.height());
		} else {
			pass.disableScissor();
		}
		RenderSystem.bindDefaultUniforms(pass);
		pass.setUniform("DynamicTransforms", draw.type.dynamicTransforms());
		pass.setUniform("Bones", batch.bones());
		for (PreparedRenderType.Texture texture : draw.type.textures()) {
			pass.bindTexture(texture.name(), texture.textureView(), texture.sampler());
		}
		pass.setVertexBuffer(0, draw.vertices.slice());
		pass.setVertexBuffer(1, batch.instances().slice());
		var indices = RenderSystem.getSequentialBuffer(PrimitiveTopology.QUADS);
		pass.setIndexBuffer(indices.getBuffer(draw.indexCount), indices.type());
		pass.drawIndexed(draw.indexCount, draw.count, 0, 0, draw.firstInstance);
	}
}
