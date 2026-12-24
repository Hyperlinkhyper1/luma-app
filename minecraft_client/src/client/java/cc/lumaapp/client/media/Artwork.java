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
	private @Nullable Texture texture;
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

	public int color() {
		return color;
	}

	private void load(byte[] bytes) {
		try {
			NativeImage cover = NativeImage.read(bytes);
			color = strongest(cover);
			texture = new Texture("cover", cover, FilterMode.LINEAR);
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.debug("Could not read a cover", e);
		}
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
		shown = null;
	}
}
