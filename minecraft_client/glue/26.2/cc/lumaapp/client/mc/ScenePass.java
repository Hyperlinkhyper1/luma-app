package cc.lumaapp.client.mc;

import cc.lumaapp.client.scene.Piece;
import com.mojang.blaze3d.pipeline.RenderPipeline;
import com.mojang.blaze3d.systems.RenderSystem;
import com.mojang.blaze3d.vertex.PoseStack;
import com.mojang.math.Axis;
import com.mojang.renderpearl.api.buffers.GpuBuffer;
import com.mojang.renderpearl.api.commands.RenderPass;
import com.mojang.renderpearl.api.pipeline.PrimitiveTopology;
import com.mojang.renderpearl.api.textures.FilterMode;
import com.mojang.renderpearl.api.textures.GpuTextureView;
import java.util.List;
import java.util.Optional;
import java.util.OptionalDouble;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.render.TextureSetup;
import net.minecraft.client.model.player.PlayerModel;
import net.minecraft.client.renderer.RenderPipelines;
import net.minecraft.client.renderer.SubmitNodeStorage;
import net.minecraft.client.renderer.entity.state.AvatarRenderState;
import net.minecraft.client.renderer.feature.FeatureRenderDispatcher;
import net.minecraft.client.renderer.state.gui.BlitRenderState;
import net.minecraft.client.renderer.state.gui.GuiRenderState;
import net.minecraft.client.renderer.texture.OverlayTexture;
import net.minecraft.client.renderer.texture.TextureAtlas;
import org.joml.Matrix3x2f;

/** The draw calls behind the menu's 3D backdrop. */
public final class ScenePass {
	private ScenePass() {
	}

	/** Draws the pieces of a place, and whatever was submitted, into a colour and a depth texture. */
	public static void draw(
		GpuTextureView color, GpuTextureView depth, RenderPipeline pipeline,
		GpuBuffer mesh, List<Piece> pieces, FeatureRenderDispatcher features, SubmitNodeStorage submits
	) {
		RenderSystem.AutoStorageIndexBuffer indices = RenderSystem.getSequentialBuffer(PrimitiveTopology.QUADS);
		GpuBuffer indexBuffer = indices.getBuffer(pieces.stream().mapToInt(piece -> piece.first() + piece.count()).max().orElse(0));
		try (RenderPass pass = RenderSystem.getDevice().createCommandEncoder()
			.createRenderPass(() -> "luma scene", color, Optional.empty(), depth, OptionalDouble.empty())
		) {
			pass.setPipeline(pipeline);
			RenderSystem.bindDefaultUniforms(pass);
			pass.bindTexture("Sampler0",
				Minecraft.getInstance().getTextureManager().getTexture(TextureAtlas.LOCATION_BLOCKS).getTextureView(),
				RenderSystem.getSamplerCache().getClampToEdge(FilterMode.NEAREST, true));
			pass.setVertexBuffer(0, mesh.slice());
			pass.setIndexBuffer(indexBuffer, indices.type());
			for (Piece piece : pieces) {
				pass.setUniform("DynamicTransforms", piece.transforms());
				pass.drawIndexed(piece.count(), 1, piece.first(), 0, 0);
			}
		}
		RenderSystem.outputColorTextureOverride = color;
		RenderSystem.outputDepthTextureOverride = depth;
		try {
			features.renderAllFeatures(submits);
		} finally {
			RenderSystem.outputColorTextureOverride = null;
			RenderSystem.outputDepthTextureOverride = null;
		}
	}

	/** Puts a finished picture under the rest of the menu. */
	public static void behindMenu(GuiRenderState gui, GpuTextureView color, int width, int height) {
		gui.addBlitToCurrentLayer(new BlitRenderState(
			RenderPipelines.GUI_TEXTURED_PREMULTIPLIED_ALPHA,
			TextureSetup.singleTexture(color, RenderSystem.getSamplerCache().getClampToEdge(FilterMode.LINEAR)),
			new Matrix3x2f(), 0, 0, width, height, 0, 1, 1, 0, -1, null));
	}

	public static void turn(PoseStack pose, float degrees) {
		pose.mulPose(Axis.YP.rotationDegrees(degrees));
	}

	public static void submitPlayer(SubmitNodeStorage submits, PlayerModel model, AvatarRenderState player, PoseStack pose) {
		submits.submitModel(
			model, player, pose, player.skin.body().texturePath(), player.lightCoords, OverlayTexture.NO_OVERLAY, 0, null);
	}
}
