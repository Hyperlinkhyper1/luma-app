package cc.lumaapp.client.menu;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.mc.Texture;
import cc.lumaapp.client.studio.Capture;
import com.mojang.blaze3d.platform.NativeImage;
import com.mojang.renderpearl.api.textures.FilterMode;
import java.io.DataInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.CompletableFuture;
import net.minecraft.resources.Identifier;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/** Screenshots scaled down to one width, read away from the game's thread as they come into view. */
final class ScreenshotPictures {
	private static final int AT_ONCE = 3;
	private static int made;

	/** A picture that can be drawn, or one without an id when the file can't be read. */
	record Picture(@Nullable Texture texture, @Nullable Identifier id, int width, int height) {
	}

	private record Read(NativeImage image, int width, int height) {
	}

	private final int widest;
	private final Map<Path, Picture> pictures = new HashMap<>();
	private final Map<Path, CompletableFuture<@Nullable Read>> reading = new HashMap<>();
	private boolean uploaded;

	ScreenshotPictures(int widest) {
		this.widest = widest;
	}

	void nextFrame() {
		uploaded = false;
	}

	/** Null as long as the file is still being read. */
	@Nullable Picture of(Path file) {
		Picture found = pictures.get(file);
		if (found != null) {
			return found;
		}
		CompletableFuture<@Nullable Read> task = reading.get(file);
		if (task == null) {
			if (reading.values().stream().filter(each -> !each.isDone()).count() < AT_ONCE) {
				reading.put(file, CompletableFuture.supplyAsync(() -> read(file), Util.ioPool()));
			}
			return null;
		}
		if (!task.isDone() || uploaded) {
			return null;
		}
		uploaded = true;
		reading.remove(file);
		found = upload(task.join());
		pictures.put(file, found);
		return found;
	}

	private static Picture upload(@Nullable Read read) {
		if (read == null) {
			return new Picture(null, null, 0, 0);
		}
		Texture texture = new Texture("screenshot", read.image, FilterMode.LINEAR);
		Identifier id = LumaClient.id("screenshot/" + made++);
		texture.showAs(id);
		return new Picture(texture, id, read.width, read.height);
	}

	private @Nullable Read read(Path file) {
		// The studio leaves a small copy of its large pictures.
		Path preview = Capture.previews().resolve(String.valueOf(file.getFileName()));
		boolean small = Files.isRegularFile(preview);
		try (InputStream in = Files.newInputStream(small ? preview : file)) {
			int[] size = small ? size(file) : null;
			NativeImage full = NativeImage.read(in);
			int width = full.getWidth();
			int height = full.getHeight();
			int realWidth = size == null ? width : size[0];
			int realHeight = size == null ? height : size[1];
			if (width <= widest) {
				return new Read(full, realWidth, realHeight);
			}
			try (full) {
				NativeImage shrunk = new NativeImage(widest, Math.max(1, height * widest / width), false);
				full.resizeSubRectTo(0, 0, width, height, shrunk);
				return new Read(shrunk, realWidth, realHeight);
			}
		} catch (IOException | UncheckedIOException | IllegalArgumentException e) {
			LumaClient.LOGGER.debug("Could not read {}", file, e);
			return null;
		}
	}

	/** The width and height a PNG starts with. */
	private static int[] size(Path file) throws IOException {
		try (DataInputStream in = new DataInputStream(Files.newInputStream(file))) {
			in.skipNBytes(16);
			return new int[] {in.readInt(), in.readInt()};
		}
	}

	void forget(Path file) {
		Picture picture = pictures.remove(file);
		if (picture != null && picture.texture != null) {
			picture.texture.close();
		}
		CompletableFuture<@Nullable Read> task = reading.remove(file);
		if (task != null) {
			task.thenAccept(read -> {
				if (read != null) {
					read.image.close();
				}
			});
		}
	}

	void close() {
		for (Path file : java.util.List.copyOf(pictures.keySet())) {
			forget(file);
		}
		for (Path file : java.util.List.copyOf(reading.keySet())) {
			forget(file);
		}
	}
}
