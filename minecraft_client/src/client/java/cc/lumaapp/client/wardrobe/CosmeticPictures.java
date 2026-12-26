package cc.lumaapp.client.wardrobe;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.mc.Texture;
import com.mojang.blaze3d.platform.NativeImage;
import com.mojang.renderpearl.api.textures.FilterMode;
import java.io.IOException;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.Semaphore;
import org.jspecify.annotations.Nullable;

/** Pictures of cosmetics, drawn away from the game's own thread as they come into view and kept until the screen closes. */
public final class CosmeticPictures {
	private static final int[] NONE = {};
	private final Semaphore atOnce = new Semaphore(2);
	private final Map<String, int[]> drawn = new ConcurrentHashMap<>();
	private final Map<String, Texture> textures = new HashMap<>();
	private boolean uploaded;

	public void nextFrame() {
		uploaded = false;
	}

	/** Null while there is nothing to show. Uploads at most one picture a frame. */
	public @Nullable Texture of(Cosmetic cosmetic, String variant) {
		return of(cosmetic, variant, 0);
	}

	public @Nullable Texture of(Cosmetic cosmetic, String variant, float offset) {
		float shift = cosmetic.clampOffset(offset);
		String textureKey = cosmetic.id + "_" + variant;
		String key = shift == 0 ? textureKey : textureKey + "@" + shift;
		Texture texture = textures.get(key);
		if (texture != null) {
			return texture;
		}
		int[] pixels = drawn.get(key);
		if (pixels == null) {
			drawn.put(key, NONE);
			Thread.ofVirtual().name("luma cosmetic picture").start(() -> draw(key, textureKey, cosmetic, shift));
			return null;
		}
		if (pixels.length == 0 || uploaded) {
			return null;
		}
		uploaded = true;
		NativeImage image = new NativeImage(CosmeticPicture.WIDTH, CosmeticPicture.HEIGHT, false);
		for (int i = 0; i < pixels.length; i++) {
			image.setPixel(i % CosmeticPicture.WIDTH, i / CosmeticPicture.WIDTH, pixels[i]);
		}
		texture = new Texture("cosmetic", image, FilterMode.LINEAR);
		textures.put(key, texture);
		drawn.put(key, NONE);
		return texture;
	}

	private void draw(String key, String textureKey, Cosmetic cosmetic, float offset) {
		atOnce.acquireUninterruptibly();
		try (var in = Catalogue.open("textures/cosmetics/" + textureKey + ".png"); NativeImage texture = NativeImage.read(in)) {
			drawn.put(key, CosmeticPicture.of(cosmetic, texture.getPixels(), texture.getWidth(), texture.getHeight(), offset));
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.warn("Could not draw {}", key, e);
		} finally {
			atOnce.release();
		}
	}

	public void close() {
		textures.values().forEach(Texture::close);
		textures.clear();
		drawn.clear();
	}
}
