package cc.lumaapp.client.scene;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.mc.ScenePass;
import cc.lumaapp.client.wardrobe.Dressing;
import com.mojang.blaze3d.ProjectionType;
import com.mojang.blaze3d.pipeline.RenderPipeline;
import com.mojang.blaze3d.platform.Lighting;
import com.mojang.blaze3d.systems.RenderSystem;
import com.mojang.blaze3d.vertex.DefaultVertexFormat;
import com.mojang.blaze3d.vertex.PoseStack;
import com.mojang.renderpearl.api.GpuFormat;
import com.mojang.renderpearl.api.buffers.GpuBuffer;
import com.mojang.renderpearl.api.buffers.GpuBufferSlice;
import com.mojang.renderpearl.api.device.GpuDevice;
import com.mojang.renderpearl.api.pipeline.ColorTargetState;
import com.mojang.renderpearl.api.pipeline.DepthStencilState;
import com.mojang.renderpearl.api.pipeline.PrimitiveTopology;
import com.mojang.renderpearl.api.textures.GpuTexture;
import com.mojang.renderpearl.api.textures.GpuTextureView;
import java.util.concurrent.CompletableFuture;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.render.GuiRenderer;
import net.minecraft.client.model.geom.EntityModelSet;
import net.minecraft.client.model.geom.ModelLayers;
import net.minecraft.client.model.player.PlayerModel;
import net.minecraft.client.renderer.BindGroupLayouts;
import net.minecraft.client.renderer.Projection;
import net.minecraft.client.renderer.ProjectionMatrixBuffer;
import net.minecraft.client.renderer.SubmitNodeStorage;
import net.minecraft.client.renderer.block.BlockStateModelSet;
import net.minecraft.client.renderer.entity.state.AvatarRenderState;
import net.minecraft.client.renderer.feature.FeatureRenderDispatcher;
import net.minecraft.client.renderer.state.gui.GuiRenderState;
import net.minecraft.util.Util;
import net.minecraft.world.entity.player.PlayerModelType;
import net.minecraft.world.level.CardinalLighting;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import org.joml.Vector4f;
import org.jspecify.annotations.Nullable;

/** Draws the village and the player into a texture, and puts that behind the menu. */
public final class SceneRenderer {
	public static final SceneRenderer INSTANCE = new SceneRenderer();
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
	private @Nullable Look asked;
	private @Nullable Look shown;
	private @Nullable CompletableFuture<VillageMesh.Built> building;
	private @Nullable GpuBuffer mesh;
	private int indexCount;

	private @Nullable EntityModelSet playerModelsFrom;
	private @Nullable PlayerModel wide;
	private @Nullable PlayerModel slim;

	private SceneRenderer() {
	}

	/** The season and weather of the village on screen, or null while there is none yet. */
	public @Nullable Look shown() {
		return shown;
	}

	/** Starts building the village if needed. True once there is one to show, which is the old one until the new one is done. */
	public boolean ready(Look wanted) {
		Minecraft minecraft = Minecraft.getInstance();
		BlockStateModelSet models = minecraft.getModelManager().getBlockStateModelSet();
		if (models != builtFrom) {
			release();
			builtFrom = models;
		}
		if (!wanted.equals(asked)) {
			stopBuilding();
			asked = wanted;
			building = CompletableFuture.supplyAsync(() -> VillageMesh.build(models, wanted), Util.backgroundExecutor());
		}
		if (building != null && building.isDone()) {
			try (VillageMesh.Built built = building.join()) {
				if (mesh != null) {
					mesh.close();
				}
				indexCount = built.mesh().drawState().indexCount();
				mesh = RenderSystem.getDevice().createBuffer(() -> "luma village", 32, built.mesh().vertexBuffer());
				shown = asked;
			} catch (RuntimeException e) {
				LumaClient.LOGGER.error("Could not build the menu's village", e);
			}
			building = null;
		}
		return mesh != null;
	}

	/** Frees the village once a world is on screen or the resources change; ready() builds it again. */
	public void release() {
		stopBuilding();
		builtFrom = null;
		asked = null;
		shown = null;
		if (mesh != null) {
			mesh.close();
			mesh = null;
		}
		EssentialCosmetics.release();
		closeTargets();
	}

	private void stopBuilding() {
		if (building != null) {
			building.thenAccept(VillageMesh.Built::close);
			building = null;
		}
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
		if (mesh == null || shown == null) {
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

		int horizon = shown.night();
		Vector4f night = new Vector4f(
			(horizon >> 16 & 0xFF) / 255.0F, (horizon >> 8 & 0xFF) / 255.0F, (horizon & 0xFF) / 255.0F, shown.weather().sight);
		GpuBufferSlice transforms = RenderSystem.getDynamicUniforms().writeTransform(new Matrix4f(state.view()), night);
		var modelView = RenderSystem.getModelViewStack();
		modelView.pushMatrix();
		modelView.set(state.view());
		submitPlayer(minecraft, state.player());
		ScenePass.draw(colorView, depthView, PIPELINE, transforms, mesh, indexCount, features, submits);
		modelView.popMatrix();

		ScenePass.behindMenu(gui, colorView, state.x1(), state.y1());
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
		ScenePass.turn(pose, 180.0F - player.bodyRot);
		pose.scale(-0.9375F, -0.9375F, 0.9375F);
		pose.translate(0.0F, -1.501F, 0.0F);
		ScenePass.submitPlayer(submits, model, player, pose);
		model.setupAnim(player);
		Dressing.submit(model, model == slim, pose, submits, player.lightCoords, player);
		EssentialCosmetics.submit(model, pose, submits, player);
	}
}
