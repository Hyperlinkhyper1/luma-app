package cc.lumaapp.client.wardrobe;

import com.mojang.blaze3d.vertex.VertexConsumer;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import org.joml.Matrix3f;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import org.jspecify.annotations.Nullable;

/**
 * Draws one cosmetic on a plain figure, in memory. The views are the ones of
 * the launcher's cards, in {@code wardrobe_views.dart}.
 */
final class CosmeticPicture {
	static final int WIDTH = 288;
	static final int HEIGHT = 216;
	private static final int FIGURE = 0xFF6B6485;
	private static final Vector3f KEY_LIGHT = new Vector3f(-0.36F, 0.72F, 0.59F);
	private static final Vector3f FILL_LIGHT = new Vector3f(0.62F, 0.28F, 0.73F);

	/** {@code span} is how many pixels of the model fit in the height of the picture. */
	private record View(float yaw, float pitch, float x, float y, float z, float span) {
		View(double yaw, double pitch, double y, double span) {
			this((float) yaw, (float) pitch, 0, (float) y, 0, (float) span);
		}

		static View of(Slot slot) {
			return switch (slot) {
				case HAT -> new View(0.5, 0.2, 31.8, 26);
				case FACE -> new View(0.42, 0.08, 27.4, 16);
				case NECK -> new View(0.4, 0.12, 22, 22);
				case TOP -> new View(0.5, 0.14, 18.6, 26);
				case BELT -> new View(0.5, 0.14, 11, 19);
				case BOTTOM -> new View(0.5, 0.12, 8, 23);
				case BOOTS -> new View(0.75, 0.28, 4.5, 18);
				case GLOVES -> new View(-0.7, 0.16, 15.4, 20);
				case CAPE -> new View(Math.PI - 0.42, 0.12, 16, 30);
				case BACK -> new View(Math.PI - 0.42, 0.12, 17, 31);
				case WINGS -> new View(Math.PI - 0.3, 0.1, 16.5, 43);
				case TAIL -> new View((float) Math.PI - 0.85F, 0.16F, 0, 11.5F, -4, 25);
				case SHOULDER -> new View(-0.35F, 0.16F, 1, 24.6F, 0, 23);
				case PET -> new View(0.3, 0.12, 27, 17);
				case AURA -> new View(0.4, 0.2, 16, 42);
			};
		}

		/** Close enough for a pet and the head it floats around to fill the picture. */
		View around(List<Quad> pet) {
			Vector3f from = new Vector3f(Float.MAX_VALUE);
			Vector3f to = new Vector3f(-Float.MAX_VALUE);
			for (Quad quad : pet) {
				for (Vector3f corner : quad.at) {
					from.min(corner);
					to.max(corner);
				}
			}
			float awayX = (from.x + to.x) / 2;
			float awayY = (from.y + to.y) / 2 - y;
			return new View(yaw, pitch, awayX / 2, y + awayY / 2, 0, Math.max(Math.abs(awayX), Math.abs(awayY)) + span);
		}

		Matrix4f matrix() {
			return new Matrix4f().rotateX(pitch).rotateY(yaw).translate(-x, -y, -z);
		}
	}

	private static final class Quad {
		final Vector3f[] at = new Vector3f[4];
		final float[] u = new float[4];
		final float[] v = new float[4];
		final Vector3f normal = new Vector3f();
		boolean glow;
	}

	/** Collects the corners a cosmetic draws. */
	private static final class Corners implements VertexConsumer {
		final List<Quad> quads = new ArrayList<>();
		private int next;

		@Override
		public void addVertex(
			float x, float y, float z, int color, float u, float v, int overlay, int light, float normalX, float normalY, float normalZ
		) {
			if (next == 0) {
				quads.add(new Quad());
			}
			Quad quad = quads.getLast();
			quad.at[next] = new Vector3f(x, y, z);
			quad.u[next] = u;
			quad.v[next] = v;
			quad.normal.set(normalX, normalY, normalZ);
			quad.glow = light != 0;
			next = (next + 1) % 4;
		}

		@Override
		public VertexConsumer addVertex(float x, float y, float z) {
			throw new UnsupportedOperationException();
		}

		@Override
		public VertexConsumer setColor(int r, int g, int b, int a) {
			return this;
		}

		@Override
		public VertexConsumer setColor(int color) {
			return this;
		}

		@Override
		public VertexConsumer setUv(float u, float v) {
			return this;
		}

		@Override
		public VertexConsumer setUv1(int u, int v) {
			return this;
		}

		@Override
		public VertexConsumer setUv2(int u, int v) {
			return this;
		}

		/** Not there in Minecraft 26.2, so it can't say that it overrides. */
		public VertexConsumer setUv3(float u, float v) {
			return this;
		}

		@Override
		public VertexConsumer setNormal(float x, float y, float z) {
			return this;
		}

		@Override
		public VertexConsumer setLineWidth(float width) {
			return this;
		}
	}

	private final int[] pixels = new int[WIDTH * HEIGHT];
	private final float[] depth = new float[WIDTH * HEIGHT];
	private final Matrix4f view;
	private final float scale;

	private CosmeticPicture(View view) {
		this.view = view.matrix();
		this.scale = HEIGHT / view.span;
		java.util.Arrays.fill(depth, Float.NEGATIVE_INFINITY);
	}

	/** The picture as ARGB, {@link #WIDTH} by {@link #HEIGHT}. {@code texels} is the cosmetic's texture, also ARGB. */
	static int[] of(Cosmetic cosmetic, int[] texels, int width, int height) {
		return of(cosmetic, texels, width, height, 0);
	}

	static int[] of(Cosmetic cosmetic, int[] texels, int width, int height, float offset) {
		Corners clothes = new Corners();
		Motion still = new Motion(0, 6, 0, null);
		Matrix4f start = new Matrix4f();
		float shift = cosmetic.clampOffset(offset);
		if (shift != 0) {
			start.translate(0, shift, 0);
		}
		for (Cosmetic.Part part : cosmetic.parts) {
			part.draw(start, new Matrix3f(), clothes, new int[] {width, height}, 0, false, still, 0, 0);
		}
		View view = View.of(cosmetic.slot);
		CosmeticPicture picture = new CosmeticPicture(cosmetic.slot == Slot.PET ? view.around(clothes.quads) : view);
		for (Quad side : figure()) {
			picture.paint(side, null, 0, 0, false);
		}
		if (cosmetic.translucent) {
			clothes.quads.sort(Comparator.comparingDouble(picture::nearness));
		}
		for (Quad side : clothes.quads) {
			picture.paint(side, texels, width, height, cosmetic.translucent);
		}
		return picture.pixels;
	}

	private static List<Quad> figure() {
		List<Quad> sides = new ArrayList<>();
		for (Bone bone : Limbs.BONES) {
			float[] box = Limbs.box(bone, 4);
			for (int axis = 0; axis < 3; axis++) {
				for (int end = 0; end < 2; end++) {
					Quad side = new Quad();
					int across = (axis + 1) % 3;
					int down = (axis + 2) % 3;
					for (int i = 0; i < 4; i++) {
						Vector3f corner = new Vector3f();
						corner.setComponent(axis, box[axis + 3 * end]);
						corner.setComponent(across, box[across + (i == 2 || i == 3 ? 3 : 0)]);
						corner.setComponent(down, box[down + (i == 1 || i == 2 ? 3 : 0)]);
						side.at[i] = corner;
					}
					side.normal.setComponent(axis, end == 0 ? -1 : 1);
					sides.add(side);
				}
			}
		}
		return sides;
	}

	private float nearness(Quad quad) {
		return view.transformPosition(new Vector3f(quad.at[0]).add(quad.at[2]).div(2)).z;
	}

	/** Seen straight on, a side stays a parallelogram: every pixel in it is so far along two of its edges. */
	private void paint(Quad quad, int @Nullable [] texels, int width, int height, boolean translucent) {
		Vector3f from = view.transformPosition(new Vector3f(quad.at[0]));
		Vector3f down = view.transformPosition(new Vector3f(quad.at[1])).sub(from);
		Vector3f across = view.transformPosition(new Vector3f(quad.at[3])).sub(from);
		float x0 = WIDTH / 2.0F + from.x * scale;
		float y0 = HEIGHT / 2.0F - from.y * scale;
		float ax = across.x * scale;
		float ay = -across.y * scale;
		float bx = down.x * scale;
		float by = -down.y * scale;
		float area = ax * by - bx * ay;
		if (Math.abs(area) < 0.001F) {
			return;
		}
		Vector3f normal = view.transformDirection(new Vector3f(quad.normal));
		if (normal.z < 0) {
			normal.negate();
		}
		float light = quad.glow ? 1
			: Math.min(1.06F, 0.56F + 0.42F * Math.max(0, normal.dot(KEY_LIGHT)) + 0.16F * Math.max(0, normal.dot(FILL_LIGHT)));
		int left = Math.max(0, (int) Math.floor(x0 + Math.min(0, ax) + Math.min(0, bx)));
		int right = Math.min(WIDTH - 1, (int) Math.ceil(x0 + Math.max(0, ax) + Math.max(0, bx)));
		int top = Math.max(0, (int) Math.floor(y0 + Math.min(0, ay) + Math.min(0, by)));
		int bottom = Math.min(HEIGHT - 1, (int) Math.ceil(y0 + Math.max(0, ay) + Math.max(0, by)));
		for (int y = top; y <= bottom; y++) {
			for (int x = left; x <= right; x++) {
				float dx = x + 0.5F - x0;
				float dy = y + 0.5F - y0;
				float s = (dx * by - dy * bx) / area;
				float t = (dy * ax - dx * ay) / area;
				if (s < 0 || t < 0 || s >= 1 || t >= 1) {
					continue;
				}
				int at = y * WIDTH + x;
				float near = from.z + across.z * s + down.z * t;
				if (near <= depth[at]) {
					continue;
				}
				int color = FIGURE;
				if (texels != null) {
					int u = Math.clamp((int) ((quad.u[0] + (quad.u[3] - quad.u[0]) * s) * width), 0, width - 1);
					int v = Math.clamp((int) ((quad.v[0] + (quad.v[1] - quad.v[0]) * t) * height), 0, height - 1);
					color = texels[v * width + u];
				}
				int alpha = color >>> 24;
				if (alpha < (translucent ? 4 : 26)) {
					continue;
				}
				if (translucent && alpha < 250) {
					pixels[at] = over(lit(color, light), pixels[at]);
				} else {
					depth[at] = near;
					pixels[at] = lit(color, light) | 0xFF000000;
				}
			}
		}
	}

	private static int lit(int color, float light) {
		int result = color & 0xFF000000;
		for (int shift = 0; shift <= 16; shift += 8) {
			result |= Math.min(255, Math.round((color >> shift & 0xFF) * light)) << shift;
		}
		return result;
	}

	private static int over(int color, int under) {
		float top = (color >>> 24) / 255.0F;
		float rest = (under >>> 24) / 255.0F * (1 - top);
		float alpha = top + rest;
		int result = Math.round(alpha * 255) << 24;
		for (int shift = 0; shift <= 16; shift += 8) {
			result |= Math.round(((color >> shift & 0xFF) * top + (under >> shift & 0xFF) * rest) / alpha) << shift;
		}
		return result;
	}
}
