package cc.lumaapp.client.ui;

import com.mojang.blaze3d.platform.NativeImage;
import com.mojang.blaze3d.systems.RenderSystem;
import com.mojang.renderpearl.api.textures.FilterMode;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.function.Supplier;
import net.minecraft.client.gui.render.TextureSetup;
import net.minecraft.client.renderer.texture.TextureResources;

/**
 * Textures the client paints for itself: glyph sheets and the corners of
 * rounded boxes, each made for one exact pixel size so nothing is scaled.
 */
final class Textures {
	private static final int KEEP_AT_MOST = 96;
	private static final Map<Object, Painted> CACHE = new HashMap<>();
	private static final List<Retired> RETIRED = new ArrayList<>();
	private static long frame;

	private Textures() {
	}

	interface Painted {
		TextureResources texture();
	}

	private record Retired(TextureResources texture, long since) {
	}

	record Plain(TextureResources texture, TextureSetup setup) implements Painted {
	}

	/**
	 * Resizing the window asks for new sizes all the way, so the cache is
	 * emptied now and then. A frame already on its way to the GPU may still
	 * use the old textures, which is why they are closed a little later.
	 */
	static void beginFrame() {
		frame++;
		RETIRED.removeIf(old -> {
			if (frame - old.since < 8) {
				return false;
			}
			old.texture.close();
			return true;
		});
		if (CACHE.size() > KEEP_AT_MOST) {
			CACHE.values().forEach(painted -> RETIRED.add(new Retired(painted.texture(), frame)));
			CACHE.clear();
		}
	}

	@SuppressWarnings("unchecked")
	static <T extends Painted> T get(Object key, Supplier<T> paint) {
		Painted found = CACHE.get(key);
		if (found == null) {
			found = paint.get();
			CACHE.put(key, found);
		}
		return (T) found;
	}

	static TextureResources upload(String label, NativeImage image, FilterMode filter) {
		try (image) {
			return TextureResources.from2dImage(
				() -> "luma " + label, image, RenderSystem.getSamplerCache().getClampToEdge(filter));
		}
	}

	private static Plain plain(String label, NativeImage image, FilterMode filter) {
		TextureResources texture = upload(label, image, filter);
		return new Plain(texture, TextureSetup.singleTexture(texture.textureView(), texture.sampler()));
	}

	private record CornerKey(int radius, int stroke) {
	}

	private record GlowKey() {
	}

	/** A disc (or ring, with a stroke) of 2r+2 pixels whose middle two are the straight edges. */
	static Plain corner(int radius, int stroke) {
		return get(new CornerKey(radius, stroke), () -> {
			int size = radius * 2 + 2;
			NativeImage image = new NativeImage(size, size, true);
			for (int y = 0; y < size; y++) {
				for (int x = 0; x < size; x++) {
					float dx = x < radius ? radius - (x + 0.5F) : x >= radius + 2 ? x + 0.5F - (radius + 2) : 0;
					float dy = y < radius ? radius - (y + 0.5F) : y >= radius + 2 ? y + 0.5F - (radius + 2) : 0;
					float distance = (float) Math.sqrt(dx * dx + dy * dy);
					float cover = Math.clamp(radius - distance + 0.5F, 0.0F, 1.0F);
					if (stroke > 0) {
						cover -= Math.clamp(radius - stroke - distance + 0.5F, 0.0F, 1.0F);
					}
					image.setPixel(x, y, Math.round(cover * 255) << 24 | 0xFFFFFF);
				}
			}
			return plain("corner " + radius, image, FilterMode.NEAREST);
		});
	}

	private record CrescentKey(int radius) {
	}

	/** The moon of luma's logo: a disc with another disc taken out of its upper right. */
	static Plain crescent(int radius) {
		return get(new CrescentKey(radius), () -> {
			int size = radius * 2;
			NativeImage image = new NativeImage(size, size, true);
			for (int y = 0; y < size; y++) {
				for (int x = 0; x < size; x++) {
					double dx = x + 0.5 - radius;
					double dy = y + 0.5 - radius;
					double disc = Math.clamp(radius - Math.hypot(dx, dy), 0, 1);
					double bite = Math.clamp(Math.hypot(dx - radius * 0.44, dy + radius * 0.34) - radius * 0.83, 0, 1);
					image.setPixel(x, y, (int) Math.round(Math.min(disc, bite) * 255) << 24 | 0xFFFFFF);
				}
			}
			return plain("crescent", image, FilterMode.NEAREST);
		});
	}

	static Plain glow() {
		return get(new GlowKey(), () -> {
			int size = 128;
			NativeImage image = new NativeImage(size, size, true);
			for (int y = 0; y < size; y++) {
				for (int x = 0; x < size; x++) {
					double dx = (x + 0.5 - size / 2.0) / (size / 2.0);
					double dy = (y + 0.5 - size / 2.0) / (size / 2.0);
					double fall = Math.max(0, 1 - Math.sqrt(dx * dx + dy * dy));
					image.setPixel(x, y, (int) Math.round(fall * fall * 255) << 24 | 0xFFFFFF);
				}
			}
			return plain("glow", image, FilterMode.LINEAR);
		});
	}
}
