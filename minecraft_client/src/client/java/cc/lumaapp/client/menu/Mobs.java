package cc.lumaapp.client.menu;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.ui.Canvas;
import com.google.gson.JsonParser;
import com.mojang.blaze3d.platform.Lighting;
import com.mojang.blaze3d.vertex.PoseStack;
import com.mojang.serialization.Codec;
import com.mojang.serialization.JsonOps;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.Reader;
import java.lang.reflect.Proxy;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.navigation.ScreenRectangle;
import net.minecraft.client.gui.render.pip.PictureInPictureRenderer;
import net.minecraft.client.model.Model;
import net.minecraft.client.renderer.SubmitNodeCollector;
import net.minecraft.client.renderer.entity.EntityRenderer;
import net.minecraft.client.renderer.entity.state.ChickenRenderState;
import net.minecraft.client.renderer.entity.state.CowRenderState;
import net.minecraft.client.renderer.entity.state.EntityRenderState;
import net.minecraft.client.renderer.entity.state.LivingEntityRenderState;
import net.minecraft.client.renderer.entity.state.NautilusRenderState;
import net.minecraft.client.renderer.entity.state.PigRenderState;
import net.minecraft.client.renderer.feature.FeatureRenderDispatcher;
import net.minecraft.client.renderer.state.gui.GuiRenderState;
import net.minecraft.client.renderer.state.gui.pip.PictureInPictureRenderState;
import net.minecraft.client.renderer.state.level.CameraRenderState;
import net.minecraft.core.registries.BuiltInRegistries;
import net.minecraft.util.Util;
import net.minecraft.world.entity.EntityType;
import net.minecraft.world.entity.animal.chicken.ChickenVariant;
import net.minecraft.world.entity.animal.cow.CowVariant;
import net.minecraft.world.entity.animal.nautilus.ZombieNautilusVariant;
import net.minecraft.world.entity.animal.pig.PigVariant;
import org.joml.Quaternionf;
import org.joml.Vector3f;
import org.jspecify.annotations.Nullable;

/**
 * Mobs as they stand in the world, without a world. Minecraft has one texture
 * for every entity on a screen, so all of these are drawn in one picture.
 */
public final class Mobs {
	private static final float TURNED = (float) Math.toRadians(28);

	private record Mob(EntityRenderState state, float x, float y, float scale) {
	}

	/** A mob and the room its model takes, in blocks. */
	private record Figure(EntityRenderState state, float centerX, float centerY, float size) {
	}

	/** All mobs of one frame, in the game's own GUI units. */
	public record Picture(
		int x0, int y0, int x1, int y1, List<Mob> mobs, @Nullable ScreenRectangle scissorArea, @Nullable ScreenRectangle bounds
	) implements PictureInPictureRenderState {
		@Override
		public float scale() {
			return 1;
		}
	}

	private static final class Renderer extends PictureInPictureRenderer<Picture> {
		@Override
		public Class<Picture> getRenderStateClass() {
			return Picture.class;
		}

		@Override
		protected void renderToTexture(Picture picture, PoseStack pose, SubmitNodeCollector submits) {
			Minecraft.getInstance().gameRenderer.lighting().setupFor(Lighting.Entry.ENTITY_IN_UI);
			float middleX = (picture.x0 + picture.x1) / 2.0F;
			float middleY = (picture.y0 + picture.y1) / 2.0F;
			for (Mob mob : picture.mobs) {
				pose.pushPose();
				pose.translate(mob.x - middleX, mob.y - middleY, 0);
				pose.scale(mob.scale, mob.scale, mob.scale);
				submit(mob.state, pose, submits);
				pose.popPose();
			}
		}

		@Override
		protected float getTranslateY(int height, int guiScale) {
			return height / 2.0F;
		}

		@Override
		protected String getTextureLabel() {
			return "luma mobs";
		}
	}

	private static @Nullable Renderer renderer;
	/** One of each mob; null for what can't be shown like this. */
	private final Map<EntityType<?>, @Nullable Figure> figures = new HashMap<>();
	private final List<Mob> drawing = new ArrayList<>();

	public static void draw(Picture picture, GuiRenderState gui, FeatureRenderDispatcher features, int guiScale) {
		if (renderer == null) {
			renderer = new Renderer();
		}
		renderer.prepare(picture, gui, features, guiScale);
	}

	private static void submit(EntityRenderState state, PoseStack pose, SubmitNodeCollector submits) {
		pose.last().pose().rotate(new Quaternionf().rotateZ((float) Math.PI).rotateX(-0.12F).rotateY(TURNED));
		pose.last().normal().rotate(new Quaternionf().rotateZ((float) Math.PI).rotateX(-0.12F).rotateY(TURNED));
		Minecraft.getInstance().getEntityRenderDispatcher().submit(state, new CameraRenderState(), 0, 0, 0, pose, submits);
	}

	/** Puts a mob in the middle of a tile. False when there is no model for it. */
	boolean add(Canvas c, EntityType<?> type, float centerX, float centerY, float size) {
		if (!figures.containsKey(type)) {
			figures.put(type, figureOf(type));
		}
		Figure figure = figures.get(type);
		if (figure == null) {
			return false;
		}
		figure.state.ageInTicks = Util.getMillis() % 1_000_000 / 50.0F;
		float scale = size / figure.size;
		drawing.add(new Mob(figure.state, c.guiExact(centerX - figure.centerX * scale), c.guiExact(centerY - figure.centerY * scale), c.guiExact(scale)));
		return true;
	}

	/** Draws what was added since the last time, cut off at the edges of an area. */
	void show(Canvas c, float x, float y, float w, float h) {
		if (drawing.isEmpty()) {
			return;
		}
		int x0 = (int) Math.floor(c.guiExact(x));
		int y0 = (int) Math.floor(c.guiExact(y));
		int x1 = (int) Math.ceil(c.guiExact(x + w));
		int y1 = (int) Math.ceil(c.guiExact(y + h));
		ScreenRectangle scissor = c.scissor();
		c.graphics.guiRenderState.addPicturesInPictureState(new Picture(
			x0, y0, x1, y1, List.copyOf(drawing), scissor, PictureInPictureRenderState.getBounds(x0, y0, x1, y1, scissor)));
		drawing.clear();
	}

	/** The mob as its renderer starts out. Measuring it also tells which ones need a world, and those are left out. */
	private static @Nullable Figure figureOf(EntityType<?> type) {
		try {
			EntityRenderState of = new EntityRenderState();
			of.entityType = type;
			EntityRenderer<?, ?> renderer = Minecraft.getInstance().getEntityRenderDispatcher().getRenderer(of);
			if (renderer == null) {
				return null;
			}
			EntityRenderState state = renderer.createRenderState();
			state.entityType = type;
			state.boundingBoxWidth = type.getWidth();
			state.boundingBoxHeight = type.getHeight();
			state.lightCoords = 0xF000F0;
			if (state instanceof LivingEntityRenderState living) {
				living.bodyRot = 180;
			}
			switch (state) {
				case PigRenderState pig -> pig.variant = variant("pig", PigVariant.NETWORK_CODEC);
				case CowRenderState cow -> cow.variant = variant("cow", CowVariant.NETWORK_CODEC);
				case ChickenRenderState chicken -> chicken.variant = variant("chicken", ChickenVariant.NETWORK_CODEC);
				case NautilusRenderState nautilus -> nautilus.variant = variant("zombie_nautilus", ZombieNautilusVariant.NETWORK_CODEC);
				default -> {
				}
			}
			Vector3f from = new Vector3f(Float.MAX_VALUE);
			Vector3f to = new Vector3f(-Float.MAX_VALUE);
			submit(state, new PoseStack(), measuring(from, to));
			if (from.x > to.x) {
				return null;
			}
			return new Figure(state, (from.x + to.x) / 2, (from.y + to.y) / 2, Math.max(0.1F, Math.max(to.x - from.x, to.y - from.y)));
		} catch (RuntimeException | IOException e) {
			LumaClient.LOGGER.info("No picture of {}: {}", BuiltInRegistries.ENTITY_TYPE.getKey(type), e.toString());
			return null;
		}
	}

	/** Takes what a renderer draws, and only looks how far the corners of its models reach. */
	private static SubmitNodeCollector measuring(Vector3f from, Vector3f to) {
		return (SubmitNodeCollector) Proxy.newProxyInstance(
			Mobs.class.getClassLoader(), new Class<?>[] {SubmitNodeCollector.class}, (self, method, args) -> {
				if (method.getDeclaringClass() == Object.class) {
					return method.getName().equals("equals") ? (Object) (self == args[0]) : method.getName().equals("hashCode") ? (Object) 0 : "measuring";
				}
				if (method.getName().equals("submitModel")) {
					measure((Model<?>) args[0], args[1], (PoseStack) args[2], from, to);
				}
				return method.getReturnType().isInstance(self) ? self : null;
			});
	}

	@SuppressWarnings("unchecked")
	private static <S> void measure(Model<S> model, Object state, PoseStack pose, Vector3f from, Vector3f to) {
		model.setupAnim((S) state);
		model.root().getExtentsForGui(pose, corner -> {
			from.min(corner);
			to.max(corner);
		});
	}

	/** The usual look of an animal that has several, which the game otherwise only knows in a world. */
	private static <T> T variant(String animal, Codec<T> codec) throws IOException {
		String path = "/data/minecraft/" + animal + "_variant/temperate.json";
		try (InputStream stream = Minecraft.class.getResourceAsStream(path)) {
			if (stream == null) {
				throw new IOException("There is no " + path);
			}
			Reader reader = new InputStreamReader(stream, StandardCharsets.UTF_8);
			return codec.parse(JsonOps.INSTANCE, JsonParser.parseReader(reader)).getOrThrow();
		}
	}
}
