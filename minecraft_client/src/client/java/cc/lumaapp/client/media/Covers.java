package cc.lumaapp.client.media;

import java.awt.RenderingHints;
import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import javax.imageio.ImageIO;

/** Makes any cover a small square PNG, the only kind of picture the game itself reads. */
public final class Covers {
	private static final int SIDE = 192;

	private Covers() {
	}

	/** Empty when it isn't a picture Java can read. */
	public static byte[] small(byte[] encoded) {
		try {
			BufferedImage cover = ImageIO.read(new ByteArrayInputStream(encoded));
			if (cover == null) {
				return new byte[0];
			}
			int side = Math.min(cover.getWidth(), cover.getHeight());
			int left = (cover.getWidth() - side) / 2;
			int top = (cover.getHeight() - side) / 2;
			BufferedImage square = new BufferedImage(SIDE, SIDE, BufferedImage.TYPE_INT_ARGB);
			var graphics = square.createGraphics();
			graphics.setRenderingHint(RenderingHints.KEY_INTERPOLATION, RenderingHints.VALUE_INTERPOLATION_BICUBIC);
			graphics.drawImage(cover, 0, 0, SIDE, SIDE, left, top, left + side, top + side, null);
			graphics.dispose();
			ByteArrayOutputStream out = new ByteArrayOutputStream();
			ImageIO.write(square, "png", out);
			return out.toByteArray();
		} catch (IOException | RuntimeException | LinkageError e) {
			return new byte[0];
		}
	}
}
