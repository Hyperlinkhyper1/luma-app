package cc.lumaapp.client.ui;

import com.mojang.blaze3d.vertex.VertexConsumer;
import net.minecraft.client.gui.GuiPipeline;
import net.minecraft.client.gui.navigation.ScreenRectangle;
import net.minecraft.client.gui.render.TextureSetup;
import net.minecraft.client.renderer.state.gui.GuiElementRenderState;
import org.jspecify.annotations.Nullable;

/** Any number of quads that share a texture. Four floats a vertex: x, y, u, v. */
record QuadState(
	GuiPipeline pipeline,
	TextureSetup textureSetup,
	float[] vertices,
	int[] colors,
	@Nullable ScreenRectangle scissorArea,
	@Nullable ScreenRectangle bounds
) implements GuiElementRenderState {
	@Override
	public void buildVertices(VertexConsumer consumer) {
		boolean textured = textureSetup.texure0() != null;
		for (int i = 0; i < colors.length; i++) {
			VertexConsumer vertex = consumer.addVertex(vertices[i * 4], vertices[i * 4 + 1], 0.0F);
			if (textured) {
				vertex.setUv(vertices[i * 4 + 2], vertices[i * 4 + 3]);
			}
			vertex.setColor(colors[i]);
		}
	}
}
