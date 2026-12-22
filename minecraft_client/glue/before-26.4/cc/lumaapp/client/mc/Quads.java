package cc.lumaapp.client.mc;

import com.mojang.blaze3d.vertex.VertexConsumer;
import com.mojang.blaze3d.pipeline.RenderPipeline;
import net.minecraft.client.gui.navigation.ScreenRectangle;
import net.minecraft.client.gui.render.TextureSetup;
import net.minecraft.client.renderer.RenderPipelines;
import net.minecraft.client.renderer.state.gui.GuiElementRenderState;
import org.jspecify.annotations.Nullable;

/** Any number of quads that share a texture, or have none. Four floats a vertex: x, y, u, v. */
public record Quads(
	TextureSetup textureSetup,
	float[] vertices,
	int[] colors,
	@Nullable ScreenRectangle scissorArea,
	@Nullable ScreenRectangle bounds
) implements GuiElementRenderState {
	private boolean textured() {
		return textureSetup.texure0() != null;
	}

	@Override
	public RenderPipeline pipeline() {
		return textured() ? RenderPipelines.GUI_TEXTURED : RenderPipelines.GUI;
	}

	@Override
	public void buildVertices(VertexConsumer consumer) {
		boolean textured = textured();
		for (int i = 0; i < colors.length; i++) {
			VertexConsumer vertex = consumer.addVertex(vertices[i * 4], vertices[i * 4 + 1], 0.0F);
			if (textured) {
				vertex.setUv(vertices[i * 4 + 2], vertices[i * 4 + 3]);
			}
			vertex.setColor(colors[i]);
		}
	}
}
