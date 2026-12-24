package cc.lumaapp.client.packs;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.mc.Texture;
import cc.lumaapp.client.media.Covers;
import com.mojang.blaze3d.platform.NativeImage;
import com.mojang.renderpearl.api.textures.FilterMode;
import java.io.IOException;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.Semaphore;
import org.jspecify.annotations.Nullable;

/** The pictures of projects, fetched as they come into view and kept until the screen closes. */
public final class ProjectPictures {
	private static final byte[] NONE = {};
	private final Semaphore atOnce = new Semaphore(4);
	private final Map<String, String> addresses = new ConcurrentHashMap<>();
	private final Map<String, byte[]> fetched = new ConcurrentHashMap<>();
	private final Map<String, Texture> textures = new HashMap<>();
	private boolean uploaded;

	public void nextFrame() {
		uploaded = false;
	}

	public void add(Map<String, String> more) {
		addresses.putAll(more);
	}

	/** Null while there is nothing to show. Uploads at most one picture a frame. */
	public @Nullable Texture of(String project) {
		Texture texture = textures.get(project);
		String address = addresses.get(project);
		if (texture != null || address == null) {
			return texture;
		}
		byte[] bytes = fetched.get(project);
		if (bytes == null) {
			fetched.put(project, NONE);
			Thread.ofVirtual().name("luma pack picture").start(() -> fetch(project, address));
			return null;
		}
		if (bytes.length == 0 || uploaded) {
			return null;
		}
		uploaded = true;
		try {
			texture = new Texture("project", NativeImage.read(bytes), FilterMode.LINEAR);
			textures.put(project, texture);
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.debug("Could not show the picture of {}", project, e);
			fetched.put(project, NONE);
		}
		return texture;
	}

	private void fetch(String project, String address) {
		try {
			atOnce.acquire();
			try {
				fetched.put(project, Covers.small(Modrinth.picture(address)));
			} finally {
				atOnce.release();
			}
		} catch (IOException | InterruptedException | RuntimeException e) {
			LumaClient.LOGGER.debug("Could not fetch the picture of {}", project, e);
		}
	}

	/** Lets go of what is on the graphics card; what was fetched is shown again when it is asked for. */
	public void close() {
		textures.values().forEach(Texture::close);
		textures.clear();
	}
}
