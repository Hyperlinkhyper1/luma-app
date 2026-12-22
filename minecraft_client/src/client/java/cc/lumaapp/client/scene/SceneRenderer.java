package cc.lumaapp.client.scene;

import cc.lumaapp.client.LumaClient;
import com.mojang.blaze3d.ProjectionType;
import com.mojang.blaze3d.pipeline.RenderPipeline;
import com.mojang.blaze3d.platform.Lighting;
import com.mojang.blaze3d.systems.RenderSystem;
import com.mojang.blaze3d.vertex.DefaultVertexFormat;
import com.mojang.blaze3d.vertex.PoseStack;
import com.mojang.math.Axis;
import com.mojang.renderpearl.api.GpuFormat;
import com.mojang.renderpearl.api.buffers.GpuBuffer;
import com.mojang.renderpearl.api.buffers.GpuBufferSlice;
import com.mojang.renderpearl.api.commands.RenderPass;
import com.mojang.renderpearl.api.device.GpuDevice;
import com.mojang.renderpearl.api.pipeline.ColorTargetState;
import com.mojang.renderpearl.api.pipeline.DepthStencilState;
import com.mojang.renderpearl.api.pipeline.PrimitiveTopology;
import com.mojang.renderpearl.api.textures.FilterMode;
import com.mojang.renderpearl.api.textures.GpuTexture;
import com.mojang.renderpearl.api.textures.GpuTextureView;
import java.util.concurrent.CompletableFuture;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.GuiPipeline;
import net.minecraft.client.gui.render.GuiRenderer;
import net.minecraft.client.gui.render.TextureSetup;
import net.minecraft.client.model.geom.EntityModelSet;
import net.minecraft.client.model.geom.ModelLayers;
import net.minecraft.client.model.player.PlayerModel;
import net.minecraft.client.renderer.BindGroupLayouts;
import net.minecraft.client.renderer.Projection;
import net.minecraft.client.renderer.ProjectionMatrixBuffer;
import net.minecraft.client.renderer.RenderPassLayouts;
import net.minecraft.client.renderer.SubmitNodeStorage;
import net.minecraft.client.renderer.block.BlockStateModelSet;
import net.minecraft.client.renderer.entity.state.AvatarRenderState;
import net.minecraft.client.renderer.feature.FeatureRenderDispatcher;
import net.minecraft.client.renderer.state.gui.BlitRenderState;
import net.minecraft.client.renderer.state.gui.GuiRenderState;
import net.minecraft.client.renderer.texture.OverlayTexture;
import net.minecraft.client.renderer.texture.TextureAtlas;
import net.minecraft.util.Util;
import net.minecraft.world.entity.player.PlayerModelType;
import net.minecraft.world.level.CardinalLighting;
import org.joml.Matrix3x2f;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import org.joml.Vector4f;
import org.jspecify.annotations.Nullable;

/** Draws the village and the player into a texture, and puts that behind the menu. */
public final class SceneRenderer {
	public static final SceneRenderer INSTANCE = new SceneRenderer();
	public static final int NIGHT = 0xFF2A2450;
	private static final float NEAR = 0.1F;
	private static final float FAR = 120.0F;
	private static final long SMOOTH_UP_TO_PIXELS = 2_600_000;

	private static final RenderPipeline PIPELINE = RenderPipeline.builder()
		.withLocation(LumaClient.id("pipeline/scene"))
		.withVertexShader(LumaClient.id("core/scene"))
		.withFragmentShader(LumaClient.id("core/scene"))
		.withShaderDefine("FOG_START", 24.0F)
		.withShaderDefine("FOG_END", 66.0F)
		.withBindGroupLayout(BindGroupLayouts.PROJECTION)
		.withBindGroupLayout(BindGroupLayouts.DYNAMIC_TRANSFORMS)
		.withBindGroupLayout(BindGroupLayouts.SAMPLER0)
		.withVertexBinding(0, DefaultVertexFormat.POSITION_TEX_COLOR)
		.withPrimitiveTopology(PrimitiveTopology.QUADS)
		.withColorTargetState(ColorTargetState.DEFAULT)
		.withDepthStencilState(DepthStencilState.DEFAULT)
		.withCull(false)
		.build();

	private final Projection projection = new Projection();
	private final SubmitNodeStorage submits = new SubmitNodeStorage();
	private @Nullable ProjectionMatrixBuffer projectionBuffer;
	private @Nullable GpuTexture color;
	private @Nullable GpuTextureView colorView;
	private @Nullable GpuTexture depth;
	private @Nullable GpuTextureView depthView;

	private @Nullable BlockStateModelSet builtFrom;
	private @Nullable CompletableFuture<VillageMesh.Built> building;
	private @Nullable GpuBuffer mesh;
	private int indexCount;

	private @Nullable EntityModelSet playerModelsFrom;
	private @Nullable PlayerModel wide;
	private @Nullable PlayerModel slim;

	private SceneRenderer() {
	}

	/** Starts building the village if needed. True once it can be shown. */
	public boolean ready() {
		Minecraft minecraft = Minecraft.getInstance();
		BlockStateModelSet models = minecraft.getModelManager().getBlockStateModelSet();
		if (models != builtFrom) {
			builtFrom = models;
			building = CompletableFuture.supplyAsync(() -> VillageMesh.build(models), Util.backgroundExecutor());
		}
		if (building != null && building.isDone()) {
			try (VillageMesh.Built built = building.join()) {
				if (mesh != null) {
					mesh.close();
				}
				indexCount = built.mesh().drawState().indexCount();
				mesh = RenderSystem.getDevice().createBuffer(() -> "luma village", 32, built.mesh().vertexBuffer());
			} catch (RuntimeException e) {
				LumaClient.LOGGER.error("Could not build the menu's village", e);
			}
			building = null;
		}
		return mesh != null;
	}

	/** Frees what the menu used; the village is rebuilt when the menu comes back. */
	public void release() {
		if (building != null) {
			building.thenAccept(VillageMesh.Built::close);
			building = null;
		}
		builtFrom = null;
		if (mesh != null) {
			mesh.close();
			mesh = null;
		}
		closeTargets();
	}

	private void closeTargets() {
		if (color != null) {
			colorView.close();
			color.close();
			depthView.close();
			depth.close();
			color = null;
		}
	}

	private void resize(int width, int height) {
		if (color != null && color.getWidth(0) == width && color.getHeight(0) == height) {
			return;
		}
		closeTargets();
		GpuDevice device = RenderSystem.getDevice();
		color = device.createTexture(() -> "luma scene", 13, GpuFormat.RGBA8_UNORM, width, height, 1, 1);
		colorView = device.createTextureView(color);
		depth = device.createTexture(() -> "luma scene depth", 9, GpuFormat.D32_FLOAT, width, height, 1, 1);
		depthView = device.createTextureView(depth);
	}

	/** Where a point in the village is on screen: 0..1 from the top left, or null behind the camera. */
	public static float @Nullable [] project(SceneState state, float x, float y, float z, float aspect) {
		Vector4f point = new Matrix4f()
			.setPerspective(state.fov() * (float) (Math.PI / 180.0), aspect, NEAR, FAR)
			.mul(state.view())
			.transform(new Vector4f(x, y, z, 1));
		if (point.w <= 0) {
			return null;
		}
		return new float[] {point.x / point.w * 0.5F + 0.5F, 0.5F - point.y / point.w * 0.5F};
	}

	public static Vector3f playerFeet() {
		return new Vector3f(Village.PLAYER_X, Village.GROUND + 1, Village.PLAYER_Z);
	}

	public void draw(SceneState state, GuiRenderState gui, FeatureRenderDispatcher features, int guiScale) {
		if (mesh == null) {
			return;
		}
		int width = state.x1() * guiScale;
		int height = state.y1() * guiScale;
		int sharper = (long) width * height <= SMOOTH_UP_TO_PIXELS ? 2 : 1;
		resize(width * sharper, height * sharper);
		if (projectionBuffer == null) {
			projectionBuffer = new ProjectionMatrixBuffer("luma scene");
		}
		Minecraft minecraft = Minecraft.getInstance();
		RenderSystem.getDevice().createCommandEncoder().clearColorAndDepthTextures(color, GuiRenderer.CLEAR_COLOR, depth, 0.0);
		projection.setupPerspective(NEAR, FAR, state.fov(), width, height);
		RenderSystem.setProjectionMatrix(projectionBuffer.getBuffer(projection), ProjectionType.PERSPECTIVE);

		Vector4f night = new Vector4f((NIGHT >> 16 & 0xFF) / 255.0F, (NIGHT >> 8 & 0xFF) / 255.0F, (NIGHT & 0xFF) / 255.0F, 1);
		GpuBufferSlice transforms = RenderSystem.getDynamicUniforms().writeTransform(new Matrix4f(state.view()), night);
		RenderSystem.AutoStorageIndexBuffer indices = RenderSystem.getSequentialBuffer(PrimitiveTopology.QUADS);
		GpuBuffer indexBuffer = indices.getBuffer(indexCount);

		var modelView = RenderSystem.getModelViewStack();
		modelView.pushMatrix();
		modelView.set(state.view());
		submitPlayer(minecraft, state.player());
		try (
			FeatureRenderDispatcher.PreparedFrame frame = features.prepareFrame(submits);
			RenderPass pass = RenderSystem.getDevice().createCommandEncoder()
				.createRenderPass(() -> "luma scene", RenderPassLayouts.COLOR_DEPTH, colorView, depthView)
		) {
			pass.setPipeline(RenderSystem.getCompiledPipeline(PIPELINE, pass.activeSubpass()));
			RenderSystem.bindDefaultUniforms(pass);
			pass.setUniform("DynamicTransforms", transforms);
			pass.setUniform("Sampler0",
				minecraft.getTextureManager().getTexture(TextureAtlas.LOCATION_BLOCKS).textureView(),
				RenderSystem.getSamplerCache().getClampToEdge(FilterMode.NEAREST, true));
			pass.setVertexBuffer(0, mesh.slice());
			pass.setIndexBuffer(indexBuffer, indices.type());
			pass.drawIndexed(indexCount, 1, 0, 0, 0);
			RenderSystem.bindDefaultUniforms(pass);
			FeatureRenderDispatcher.renderAllFeatures(pass, frame);
		}
		modelView.popMatrix();

		gui.addBlitToCurrentLayer(new BlitRenderState(
			GuiPipeline.TEXTURED_PREMULTIPLIED_ALPHA,
			TextureSetup.singleTexture(colorView, RenderSystem.getSamplerCache().getClampToEdge(FilterMode.LINEAR)),
			new Matrix3x2f(), 0, 0, state.x1(), state.y1(), 0, 1, 1, 0, -1, null));
	}

	private void submitPlayer(Minecraft minecraft, AvatarRenderState player) {
		EntityModelSet models = minecraft.getModelManager().entityModels().get();
		if (models != playerModelsFrom) {
			playerModelsFrom = models;
			wide = new PlayerModel(models.bakeLayer(ModelLayers.PLAYER), false);
			slim = new PlayerModel(models.bakeLayer(ModelLayers.PLAYER_SLIM), true);
		}
		minecraft.gameRenderer.lighting().updateLevel(CardinalLighting.Type.DEFAULT);
		minecraft.gameRenderer.lighting().setupFor(Lighting.Entry.LEVEL);
		PlayerModel model = player.skin.model() == PlayerModelType.SLIM ? slim : wide;
		PoseStack pose = new PoseStack();
		Vector3f feet = playerFeet();
		pose.translate(feet.x, feet.y, feet.z);
		pose.rotateDegrees(Axis.YP, 180.0F - player.bodyRot);
		pose.scale(-0.9375F, -0.9375F, 0.9375F);
		pose.translate(0.0F, -1.501F, 0.0F);
		submits.submitModel(
			model, player, pose, player.skin.body().texturePath(), player.lightCoords, OverlayTexture.NO_OVERLAY, 0);
	}
}
