package cc.lumaapp.client.mc;

import cc.lumaapp.client.entity.EntityBatch;
import com.mojang.blaze3d.systems.RenderSystem;
import com.mojang.blaze3d.systems.ScissorState;
import com.mojang.renderpearl.api.commands.RenderPass;
import com.mojang.renderpearl.api.pipeline.PrimitiveTopology;
import com.mojang.renderpearl.api.pipeline.RenderPipeline;
import com.mojang.renderpearl.api.pipeline.ShaderType;
import net.minecraft.client.renderer.feature.ModelFeatureRenderer;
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
		return pipeline.getShaders().get(ShaderType.VERTEX);
	}

	public static Identifier fragmentShader(RenderPipeline pipeline) {
		return pipeline.getShaders().get(ShaderType.FRAGMENT);
	}

	public static void copyColorTargets(RenderPipeline from, RenderPipeline.Builder to) {
		var targets = from.getColorTargetStates();
		for (int i = 0; i < targets.size(); i++) {
			if (targets.get(i) != null) {
				to.withColorTargetState(i, targets.get(i));
			}
		}
	}

	/** Where the model's texture is in its atlas: the corner, then the size. */
	public static void uv(ModelFeatureRenderer.Submit<?> submit, float[] uv) {
		var sprite = submit.uvMapping();
		uv[0] = sprite != null ? sprite.getU(0) : 0;
		uv[1] = sprite != null ? sprite.getV(0) : 0;
		uv[2] = sprite != null ? sprite.getU(1) - uv[0] : 1;
		uv[3] = sprite != null ? sprite.getV(1) - uv[1] : 1;
	}

	public static void draw(EntityBatch batch, int group, RenderPass pass) {
		for (EntityBatch.Draw draw : batch.draws(group)) {
			draw(batch, draw, pass);
		}
	}

	private static void draw(EntityBatch batch, EntityBatch.Draw draw, RenderPass pass) {
		pass.setPipeline(RenderSystem.getCompiledPipeline(draw.pipeline));
		ScissorState scissor = draw.type.scissorState();
		if (scissor.enabled()) {
			pass.enableScissor(scissor.x(), scissor.y(), scissor.width(), scissor.height());
		}
		RenderSystem.bindDefaultUniforms(pass);
		pass.setUniform("DynamicTransforms", draw.type.dynamicTransforms());
		pass.setUniform("Bones", batch.bones());
		for (PreparedRenderType.Texture texture : draw.type.textures()) {
			pass.setUniform(texture.name(), texture.textureView(), texture.sampler());
		}
		pass.setVertexBuffer(0, draw.vertices.slice());
		pass.setVertexBuffer(1, batch.instances().slice());
		var indices = RenderSystem.getSequentialBuffer(PrimitiveTopology.QUADS);
		pass.setIndexBuffer(indices.getBuffer(), indices.type());
		pass.drawIndexed(draw.indexCount, draw.count, 0, 0, draw.firstInstance);
	}
}
