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
import com.mojang.renderpearl.api.device.GpuDevice;
import com.mojang.renderpearl.api.pipeline.ColorTargetState;
import com.mojang.renderpearl.api.pipeline.DepthStencilState;
import com.mojang.renderpearl.api.pipeline.PrimitiveTopology;
import com.mojang.renderpearl.api.textures.GpuTexture;
import com.mojang.renderpearl.api.textures.GpuTextureView;
import java.util.ArrayList;
import java.util.List;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.render.GuiRenderer;
import net.minecraft.client.model.geom.EntityModelSet;
import net.minecraft.client.model.geom.ModelLayers;
import net.minecraft.client.model.player.PlayerModel;
import net.minecraft.client.renderer.BindGroupLayouts;
import net.minecraft.client.renderer.Projection;
import net.minecraft.client.renderer.ProjectionMatrixBuffer;
import net.minecraft.client.renderer.SubmitNodeStorage;
import net.minecraft.client.renderer.entity.state.AvatarRenderState;
import net.minecraft.client.renderer.entity.state.EntityRenderState;
import net.minecraft.client.renderer.feature.FeatureRenderDispatcher;
import net.minecraft.client.renderer.state.gui.GuiRenderState;
import net.minecraft.client.renderer.texture.TextureAtlas;
import net.minecraft.util.Util;
import net.minecraft.world.entity.player.PlayerModelType;
import net.minecraft.world.level.CardinalLighting;
import net.minecraft.world.phys.shapes.Shapes;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import org.joml.Vector4f;
import org.jspecify.annotations.Nullable;

/** Draws a place and who is in it into a texture, and puts that behind the menu. */
public final class SceneRenderer {
	public static final SceneRenderer INSTANCE = new SceneRenderer();
	private static final float NEAR = 0.1F;
	private static final float FAR = 120.0F;
	private static final long SMOOTH_UP_TO_PIXELS = 2_600_000;
	private static final float SHADOW = 0.5F;
	/** The corner a closed door that looks south turns around. */
	private static final float HINGE_X = 14.5F / 16;
	private static final float HINGE_Z = 1.5F / 16;
	private static final long TICK = 50;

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
		.withCull(true)
		.build();

	private final Projection projection = new Projection();
	private final SubmitNodeStorage submits = new SubmitNodeStorage();
	private @Nullable ProjectionMatrixBuffer projectionBuffer;
	private @Nullable GpuTexture color;
	private @Nullable GpuTextureView colorView;
	private @Nullable GpuTexture depth;
	private @Nullable GpuTextureView depthView;

	private final Stage village = new Stage();
	private final Stage shop = new Stage();
	private long animatedAt;

	private @Nullable EntityModelSet playerModelsFrom;
	private @Nullable PlayerModel wide;
	private @Nullable PlayerModel slim;

	private SceneRenderer() {
	}

	private Stage stage(Place place) {
		return place instanceof Shop ? shop : village;
	}

	/** The season and weather of the village on screen, or null while there is none yet. */
	public @Nullable Look shown() {
		return (Look) village.shown;
	}

	/**
	 * Starts building a place if needed. True once there is one to show, which
	 * for the village is the old one until the new one is done.
	 */
	public boolean ready(Place wanted) {
		Stage stage = stage(wanted);
		boolean any = stage.ready(Minecraft.getInstance().getModelManager().getBlockStateModelSet(), wanted);
		return any && (stage == village || wanted == stage.shown);
	}

	/** Where people can walk in a place, or null while it is not there yet. */
	public @Nullable Ground ground(Place place) {
		return stage(place).ground;
	}

	/** Frees the places once a world is on screen; ready() builds them again. */
	public void release() {
		village.release();
		shop.release();
		EssentialCosmetics.release();
		closeTargets();
	}

	/** Frees the shop, which nobody is in any more. */
	public void leaveShop() {
		shop.release();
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

	private static Matrix4f camera(SceneState state, float aspect) {
		return new Matrix4f().setPerspective(state.fov() * (float) (Math.PI / 180.0), aspect, NEAR, FAR).mul(state.view());
	}

	/** Where a point in the place is on screen: 0..1 from the top left, or null behind the camera. */
	public static float @Nullable [] project(SceneState state, float x, float y, float z, float aspect) {
		Vector4f point = camera(state, aspect).transform(new Vector4f(x, y, z, 1));
		if (point.w <= 0) {
			return null;
		}
		return new float[] {point.x / point.w * 0.5F + 0.5F, 0.5F - point.y / point.w * 0.5F};
	}

	/** The x and z where a point on screen, 0..1 from the top left, is at the height {@code y}. Null above the horizon. */
	public static float @Nullable [] onGround(SceneState state, float u, float v, float y, float aspect) {
		Matrix4f back = camera(state, aspect).invert();
		Vector3f near = back.transformProject(new Vector3f(u * 2 - 1, 1 - v * 2, 0));
		Vector3f far = back.transformProject(new Vector3f(u * 2 - 1, 1 - v * 2, 0.5F));
		Vector3f ray = far.sub(near);
		float along = (y - near.y) / ray.y;
		return along > 0 && Float.isFinite(along) ? new float[] {near.x + ray.x * along, near.z + ray.z * along} : null;
	}

	/** Where the player stands in the village when they are not on their way anywhere. */
	public static Vector3f playerFeet() {
		return new Vector3f(Village.PLAYER_X, Village.GROUND + 1, Village.PLAYER_Z);
	}

	public void draw(SceneState state, GuiRenderState gui, FeatureRenderDispatcher features, int guiScale) {
		Stage stage = stage(state.place());
		Place place = stage.shown;
		if (stage.mesh == null || place == null) {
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
		animate(minecraft);
		RenderSystem.getDevice().createCommandEncoder().clearColorAndDepthTextures(color, GuiRenderer.CLEAR_COLOR, depth, 0.0);
		projection.setupPerspective(NEAR, FAR, state.fov(), width, height);
		RenderSystem.setProjectionMatrix(projectionBuffer.getBuffer(projection), ProjectionType.PERSPECTIVE);

		var modelView = RenderSystem.getModelViewStack();
		modelView.pushMatrix();
		modelView.set(state.view());
		prepareModels(minecraft);
		for (Figure figure : state.figures()) {
			submit(figure, stage.ground);
		}
		ScenePass.draw(colorView, depthView, PIPELINE, stage.mesh, pieces(stage, place, state), features, submits);
		modelView.popMatrix();

		ScenePass.behindMenu(gui, colorView, state.x1(), state.y1());
	}

	/** Everything that stands still, and then each door turned on its hinges. */
	private static List<Piece> pieces(Stage stage, Place place, SceneState state) {
		int horizon = place.night();
		Vector4f night = new Vector4f(
			(horizon >> 16 & 0xFF) / 255.0F, (horizon >> 8 & 0xFF) / 255.0F, (horizon & 0xFF) / 255.0F, place.sight());
		List<Piece> pieces = new ArrayList<>();
		int still = stage.doors.isEmpty() ? stage.indexCount : stage.doors.getFirst().first();
		pieces.add(new Piece(RenderSystem.getDynamicUniforms().writeTransform(new Matrix4f(state.view()), night), 0, still));
		for (PlaceMesh.Door door : stage.doors) {
			float open = 0;
			for (Shop shop : Shop.values()) {
				if (shop.ordinal() < state.doors().length && shop.hasDoor(door.x(), door.z())) {
					open = state.doors()[shop.ordinal()];
				}
			}
			float hingeX = door.x() + HINGE_X;
			float hingeZ = door.z() + HINGE_Z;
			Matrix4f view = new Matrix4f(state.view())
				.translate(hingeX, 0, hingeZ).rotateY(open * (float) Math.PI * 0.47F).translate(-hingeX, 0, -hingeZ);
			pieces.add(new Piece(RenderSystem.getDynamicUniforms().writeTransform(view, night), door.first(), door.count()));
		}
		return pieces;
	}

	/** Minecraft only moves its fire, lanterns and water while a world is running, so the menu does that itself. */
	private void animate(Minecraft minecraft) {
		long now = Util.getMillis();
		if (minecraft.level != null || now - animatedAt < TICK) {
			return;
		}
		animatedAt = now - animatedAt < 2 * TICK ? animatedAt + TICK : now;
		if (minecraft.getTextureManager().getTexture(TextureAtlas.LOCATION_BLOCKS) instanceof TextureAtlas atlas) {
			atlas.cycleAnimationFrames();
		}
	}

	private void prepareModels(Minecraft minecraft) {
		EntityModelSet models = minecraft.getModelManager().entityModels().get();
		if (models != playerModelsFrom) {
			playerModelsFrom = models;
			wide = new PlayerModel(models.bakeLayer(ModelLayers.PLAYER), false);
			slim = new PlayerModel(models.bakeLayer(ModelLayers.PLAYER_SLIM), true);
		}
		minecraft.gameRenderer.lighting().updateLevel(CardinalLighting.Type.DEFAULT);
		minecraft.gameRenderer.lighting().setupFor(Lighting.Entry.LEVEL);
	}

	private void submit(Figure figure, @Nullable Ground ground) {
		AvatarRenderState state = figure.state();
		PlayerModel model = state.skin.model() == PlayerModelType.SLIM ? slim : wide;
		PoseStack pose = new PoseStack();
		pose.translate(figure.x(), figure.y(), figure.z());
		submits.submitShadow(pose, SHADOW, shadow(figure, ground));
		ScenePass.turn(pose, 180.0F - state.bodyRot);
		pose.scale(-0.9375F, -0.9375F, 0.9375F);
		pose.translate(0.0F, -1.501F, 0.0F);
		ScenePass.submitPlayer(submits, model, state, pose);
		model.setupAnim(state);
		Dressing.submit(model, model == slim, pose, submits, state.lightCoords, state);
		if (figure.isPlayer()) {
			EssentialCosmetics.submit(model, pose, submits, state);
		}
	}

	/** The blocks around someone's feet, each at its own height. What is much higher or lower gets no shadow. */
	private static List<EntityRenderState.ShadowPiece> shadow(Figure figure, @Nullable Ground ground) {
		List<EntityRenderState.ShadowPiece> pieces = new ArrayList<>();
		for (int x = (int) Math.floor(figure.x() - SHADOW); x <= figure.x() + SHADOW; x++) {
			for (int z = (int) Math.floor(figure.z() - SHADOW); z <= figure.z() + SHADOW; z++) {
				float height = ground == null ? Float.NaN : ground.height(x + 0.5F, z + 0.5F);
				float above = Float.isNaN(height) ? 0 : height - figure.y();
				if (Math.abs(above) < 0.3F) {
					pieces.add(new EntityRenderState.ShadowPiece(x - figure.x(), above + 0.01F, z - figure.z(), Shapes.block(), 0.55F));
				}
			}
		}
		return pieces;
	}
}
