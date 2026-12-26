package cc.lumaapp.client.wardrobe;

import com.google.gson.JsonArray;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.mojang.blaze3d.vertex.PoseStack;
import com.mojang.blaze3d.vertex.VertexConsumer;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import net.minecraft.util.LightCoordsUtil;
import org.joml.Matrix3f;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import org.jspecify.annotations.Nullable;

/**
 * Something to wear, drawn in 3D over the player's skin. The launcher draws
 * the same one from the same file, in {@code avatar_model.dart}: a change to
 * how it is read belongs in both.
 */
public final class Cosmetic {
	private static final float SLIM = 0.75F;

	public final String id;
	public final Slot slot;
	private final Map<String, String> names;
	/** Lets what is behind it show through. */
	final boolean translucent;
	/** How many pictures its textures hold, one below the other, shown in turn. */
	final int frames;
	private final float frameTime;
	/** How far down and up a simple face item can move, in head pixels, or null when fixed. */
	public final float @Nullable [] shift;
	public final List<String> variants = new ArrayList<>();
	/** The colour that stands for each variant. */
	public final List<Integer> swatches = new ArrayList<>();
	final List<Part> parts = new ArrayList<>();

	private Cosmetic(String id, Slot slot, Map<String, String> names, boolean translucent, int frames, float frameTime,
		float @Nullable [] shift) {
		this.id = id;
		this.slot = slot;
		this.names = names;
		this.translucent = translucent;
		this.frames = frames;
		this.frameTime = frameTime;
		this.shift = shift;
	}

	static Cosmetic read(JsonObject json) {
		JsonArray shiftJson = json.getAsJsonArray("shift");
		float[] shift = shiftJson != null && shiftJson.size() == 2
			? new float[] {shiftJson.get(0).getAsFloat(), shiftJson.get(1).getAsFloat()}
			: null;
		Cosmetic cosmetic = new Cosmetic(
			json.get("id").getAsString(),
			Slot.valueOf(json.get("slot").getAsString().toUpperCase(Locale.ROOT)),
			Catalogue.names(json),
			json.has("translucent") && json.get("translucent").getAsBoolean(),
			json.has("frames") ? json.get("frames").getAsInt() : 1,
			json.has("frameTime") ? json.get("frameTime").getAsFloat() : 0,
			shift);
		for (JsonElement variant : json.getAsJsonArray("variants")) {
			cosmetic.variants.add(variant.getAsJsonObject().get("id").getAsString());
			cosmetic.swatches.add(0xFF000000 | Integer.parseInt(variant.getAsJsonObject().get("swatch").getAsString(), 16));
		}
		for (JsonElement part : json.getAsJsonArray("parts")) {
			cosmetic.parts.add(Part.read(part.getAsJsonObject(), Bone.ROOT));
		}
		return cosmetic;
	}

	public String name() {
		return Catalogue.inOwnLanguage(names);
	}

	/** {@code variant} when there is such a one, else the first. */
	String variantOr(@Nullable String variant) {
		return variants.contains(variant) ? variant : variants.getFirst();
	}

	public boolean movable() {
		return shift != null;
	}

	public float clampOffset(float offset) {
		if (shift == null || !Float.isFinite(offset)) {
			return 0;
		}
		float clamped = Math.clamp(offset, shift[0], shift[1]);
		return clamped == 0 ? 0 : clamped;
	}

	/** How far down a texture of {@code height} the picture for this moment starts. */
	int frameTop(float seconds, int height) {
		return frames == 1 ? 0 : (int) (seconds / frameTime) % frames * (height / frames);
	}

	private static float[] numbers(JsonObject json, String key, int count) {
		float[] numbers = new float[count];
		JsonArray given = json.getAsJsonArray(key);
		for (int i = 0; given != null && i < count; i++) {
			numbers[i] = given.get(i).getAsFloat();
		}
		return numbers;
	}

	/** Movement a part keeps making by itself: {@code by * sin(2π(t / every + at))}. */
	private record Wave(int axis, float by, float every, float at) {
		static Wave read(JsonObject json) {
			int axis = List.of("rx", "ry", "rz", "px", "py", "pz").indexOf(json.get("on").getAsString());
			return new Wave(axis, json.get("by").getAsFloat(), json.get("every").getAsFloat(),
				json.has("at") ? json.get("at").getAsFloat() : 0);
		}
	}

	/** Boxes that move together around a point. The parts in it move along. */
	static final class Part {
		final Bone bone;
		private final float[] pivot;
		private final float[] turn;
		private final float spin;
		private final boolean drape;
		private final float clear;
		private final boolean ring;
		private final List<Wave> waves = new ArrayList<>();
		private final List<Part> parts = new ArrayList<>();
		private final List<Face> faces = new ArrayList<>();
		private final List<Face> slimFaces = new ArrayList<>();

		private Part(JsonObject json, Bone bone) {
			this.bone = bone;
			this.pivot = numbers(json, "pivot", 3);
			this.turn = numbers(json, "turn", 3);
			this.spin = json.has("spin") ? json.get("spin").getAsFloat() : 0;
			this.drape = json.has("drape") && json.get("drape").getAsBoolean();
			this.clear = json.has("clear") ? json.get("clear").getAsFloat() : 0;
			this.ring = json.has("ring") && json.get("ring").getAsBoolean();
		}

		static Part read(JsonObject json, Bone parent) {
			Part part = new Part(json, json.has("bone") ? Bone.of(json.get("bone").getAsString()) : parent);
			if (json.has("waves")) {
				json.getAsJsonArray("waves").forEach(wave -> part.waves.add(Wave.read(wave.getAsJsonObject())));
			}
			if (json.has("cubes")) {
				for (JsonElement cube : json.getAsJsonArray("cubes")) {
					Face.addCube(part.faces, cube.getAsJsonObject(), null);
					Face.addCube(part.slimFaces, cube.getAsJsonObject(), part.bone);
				}
			}
			if (json.has("parts")) {
				json.getAsJsonArray("parts").forEach(child -> part.parts.add(read(child.getAsJsonObject(), part.bone)));
			}
			return part;
		}

		/**
		 * Draws the part and what is in it, with {@code pose} at its bone. {@code texels} is the texture's size,
		 * {@code below} where on it the picture of this moment starts.
		 */
		void draw(PoseStack.Pose pose, VertexConsumer out, int[] texels, int below, boolean slim, Motion motion, int light, int overlay) {
			draw(pose, out, texels, below, 0, slim, motion, light, overlay);
		}

		void draw(
			PoseStack.Pose pose, VertexConsumer out, int[] texels, int below, float offset, boolean slim, Motion motion, int light, int overlay
		) {
			Matrix4f place = bone.space(pose.pose());
			if (offset != 0) {
				place.translate(0, offset, 0);
			}
			Matrix3f normals = new Matrix3f(pose.normal()).scale(1, -1, -1);
			draw(place, normals, out, texels, below, slim, motion, light, overlay);
		}

		/** Draws it with {@code parent} as the catalogue's own space. */
		void draw(
			Matrix4f parent, Matrix3f parentNormals, VertexConsumer out, int[] texels, int below, boolean slim, Motion motion, int light,
			int overlay
		) {
			Matrix4f place = new Matrix4f(parent);
			Matrix3f normals = new Matrix3f(parentNormals);
			if (drape) {
				float lift = radians(motion.lift());
				float sway = radians(motion.sway());
				place.translate(pivot[0], pivot[1], pivot[2])
					.rotateX(lift).rotateZ(-sway).rotateY(sway)
					.translate(-pivot[0], -pivot[1], -pivot[2]);
				normals.rotateX(lift).rotateZ(-sway).rotateY(sway);
			}
			float[] move = {turn[0], turn[1] + spin * motion.seconds() % 360, turn[2], 0, 0, 0};
			for (Wave wave : waves) {
				move[wave.axis] += wave.by * (float) Math.sin(2 * Math.PI * (motion.seconds() / wave.every + wave.at));
			}
			place.translate(pivot[0] + move[3], pivot[1] + move[4], pivot[2] + move[5])
				.rotateZYX(radians(move[2]), radians(move[1]), radians(move[0]))
				.translate(-pivot[0], -pivot[1], -pivot[2]);
			normals.rotateZYX(radians(move[2]), radians(move[1]), radians(move[0]));
			if (clear > 0 && motion.limbs() != null) {
				makeRoom(place, motion.limbs().reach(place, pivot) - clear);
			}
			for (Face face : slim ? slimFaces : faces) {
				face.draw(place, normals, out, texels, below, light, overlay);
			}
			for (Part part : parts) {
				part.draw(place, normals, out, texels, below, slim, motion, light, overlay);
			}
		}

		/** Goes {@code out} further from the player: a ring by getting wider, anything else along z. */
		private void makeRoom(Matrix4f place, float out) {
			if (out <= 0) {
				return;
			}
			if (ring) {
				float wider = 1 + out / clear;
				place.translate(pivot[0], 0, pivot[2]).scale(wider, 1, wider).translate(-pivot[0], 0, -pivot[2]);
			} else {
				place.translate(0, 0, out);
			}
		}

		private static float radians(float degrees) {
			return (float) Math.toRadians(degrees);
		}
	}

	/** One side of a box: its corners from the top left, down and round, with the patch of texture on it. */
	private record Face(float[] corners, float[] normal, int u, int v, int w, int h, boolean glow) {
		/** Boxes on the narrow {@code arm} of a slim skin are three quarters as wide. */
		static void addCube(List<Face> into, JsonObject json, @Nullable Bone arm) {
			float[] at = numbers(json, "at", 3);
			float[] size = numbers(json, "size", 3);
			float[] uv = numbers(json, "uv", 2);
			float[] tex = numbers(json, "tex", 3);
			float grow = json.has("grow") ? json.get("grow").getAsFloat() : 0;
			boolean glow = json.has("glow") && json.get("glow").getAsBoolean();
			float x0 = at[0];
			float x1 = at[0] + size[0];
			if (arm != null && arm.isArm()) {
				float shoulder = arm == Bone.RIGHT_ARM ? -4 : 4;
				x0 = shoulder + (x0 - shoulder) * SLIM;
				x1 = shoulder + (x1 - shoulder) * SLIM;
			}
			x0 -= grow;
			x1 += grow;
			float y0 = at[1] - grow;
			float y1 = at[1] + size[1] + grow;
			float z0 = at[2] - grow;
			float z1 = at[2] + size[2] + grow;
			boolean wide = x1 > x0;
			boolean high = y1 > y0;
			boolean deep = z1 > z0;
			int u = (int) uv[0];
			int v = (int) uv[1];
			int tw = (int) tex[0];
			int th = (int) tex[1];
			int td = (int) tex[2];
			if (wide && high) {
				into.add(new Face(new float[] {x0, y1, z1, x0, y0, z1, x1, y0, z1, x1, y1, z1},
					new float[] {0, 0, 1}, u + td, v + td, tw, th, glow));
			}
			// A box without depth is a sheet: its front shows from behind as well.
			if (wide && high && deep) {
				into.add(new Face(new float[] {x1, y1, z0, x1, y0, z0, x0, y0, z0, x0, y1, z0},
					new float[] {0, 0, -1}, u + 2 * td + tw, v + td, tw, th, glow));
			}
			if (deep && high && td > 0) {
				into.add(new Face(new float[] {x0, y1, z0, x0, y0, z0, x0, y0, z1, x0, y1, z1},
					new float[] {-1, 0, 0}, u, v + td, td, th, glow));
				into.add(new Face(new float[] {x1, y1, z1, x1, y0, z1, x1, y0, z0, x1, y1, z0},
					new float[] {1, 0, 0}, u + td + tw, v + td, td, th, glow));
			}
			if (wide && deep && td > 0) {
				into.add(new Face(new float[] {x0, y1, z0, x0, y1, z1, x1, y1, z1, x1, y1, z0},
					new float[] {0, 1, 0}, u + td, v, tw, td, glow));
				into.add(new Face(new float[] {x0, y0, z1, x0, y0, z0, x1, y0, z0, x1, y0, z1},
					new float[] {0, -1, 0}, u + td + tw, v, tw, td, glow));
			}
		}

		void draw(Matrix4f place, Matrix3f normals, VertexConsumer out, int[] texels, int below, int light, int overlay) {
			Vector3f towards = normals.transform(new Vector3f(normal)).normalize();
			Vector3f corner = new Vector3f();
			for (int i = 0; i < 4; i++) {
				place.transformPosition(corners[i * 3], corners[i * 3 + 1], corners[i * 3 + 2], corner);
				float across = i == 0 || i == 1 ? u : u + w;
				float down = below + (i == 0 || i == 3 ? v : v + h);
				out.addVertex(corner.x, corner.y, corner.z, -1, across / texels[0], down / texels[1], overlay,
					glow ? LightCoordsUtil.FULL_BRIGHT : light, towards.x, towards.y, towards.z);
			}
		}
	}
}
