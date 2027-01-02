package cc.lumaapp.client.media;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.mc.Texture;
import cc.lumaapp.client.ui.Palette;
import com.mojang.blaze3d.platform.NativeImage;
import com.mojang.renderpearl.api.textures.FilterMode;
import java.io.IOException;
import org.jspecify.annotations.Nullable;

/** The cover of the song that is playing, and a colour from it for the card. */
public final class Artwork {
	/** The one cover there is: the menu and the overlay show the same song. */
	public static final Artwork CURRENT = new Artwork();
	private byte @Nullable [] shown;
	private static final int PIXELS = 32;
	private @Nullable Texture texture;
	private @Nullable Texture pixels;
	private int color = Palette.ACCENT;

	private Artwork() {
	}

	/** The picture to draw, or null while there is no cover. */
	public @Nullable Texture of(Track track) {
		if (track.artwork() != shown) {
			close();
			color = Palette.ACCENT;
			shown = track.artwork();
			if (shown.length > 0) {
				load(shown);
			}
		}
		return texture;
	}

	/** The same picture in 32 by 32 large pixels, for the overlay. */
	public @Nullable Texture pixels(Track track) {
		of(track);
		return pixels;
	}

	public int color() {
		return color;
	}

	private void load(byte[] bytes) {
		try {
			NativeImage cover = NativeImage.read(bytes);
			color = strongest(cover);
			pixels = new Texture("cover in pixels", coarse(cover), FilterMode.NEAREST);
			texture = new Texture("cover", cover, FilterMode.LINEAR);
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.debug("Could not read a cover", e);
		}
	}

	private static NativeImage coarse(NativeImage image) {
		NativeImage small = new NativeImage(PIXELS, PIXELS, false);
		for (int y = 0; y < PIXELS; y++) {
			for (int x = 0; x < PIXELS; x++) {
				int left = x * image.getWidth() / PIXELS;
				int top = y * image.getHeight() / PIXELS;
				int right = Math.max(left + 1, (x + 1) * image.getWidth() / PIXELS);
				int bottom = Math.max(top + 1, (y + 1) * image.getHeight() / PIXELS);
				small.setPixel(x, y, average(image, left, top, right, bottom));
			}
		}
		return small;
	}

	private static int average(NativeImage image, int left, int top, int right, int bottom) {
		int red = 0;
		int green = 0;
		int blue = 0;
		for (int y = top; y < bottom; y++) {
			for (int x = left; x < right; x++) {
				int pixel = image.getPixel(x, y);
				red += pixel >> 16 & 0xFF;
				green += pixel >> 8 & 0xFF;
				blue += pixel & 0xFF;
			}
		}
		int count = (right - left) * (bottom - top);
		return 0xFF000000 | red / count << 16 | green / count << 8 | blue / count;
	}

	private static int strongest(NativeImage image) {
		double red = 0;
		double green = 0;
		double blue = 0;
		double total = 0.0001;
		for (int y = 0; y < image.getHeight(); y += 6) {
			for (int x = 0; x < image.getWidth(); x += 6) {
				int pixel = image.getPixel(x, y);
				int r = pixel >> 16 & 0xFF;
				int g = pixel >> 8 & 0xFF;
				int b = pixel & 0xFF;
				int brightest = Math.max(r, Math.max(g, b));
				double weight = 0.02 + brightest / 255.0 * (brightest - Math.min(r, Math.min(g, b))) / 255.0;
				red += r * weight;
				green += g * weight;
				blue += b * weight;
				total += weight;
			}
		}
		double lift = Math.max(1, 190 / Math.max(1, Math.max(red, Math.max(green, blue)) / total));
		int r = (int) Math.min(255, red / total * lift);
		int g = (int) Math.min(255, green / total * lift);
		int b = (int) Math.min(255, blue / total * lift);
		return 0xFF000000 | r << 16 | g << 8 | b;
	}

	private void close() {
		if (texture != null) {
			texture.close();
			texture = null;
		}
		if (pixels != null) {
			pixels.close();
			pixels = null;
		}
		shown = null;
	}
}
