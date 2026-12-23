package cc.lumaapp.client.menu;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.mc.Game;
import cc.lumaapp.client.mc.Texture;
import com.mojang.blaze3d.platform.NativeImage;
import com.mojang.renderpearl.api.textures.FilterMode;
import java.io.IOException;
import java.util.HashMap;
import java.util.Map;
import net.minecraft.resources.Identifier;
import net.minecraft.server.packs.repository.Pack;
import org.jspecify.annotations.Nullable;

/** The pictures of resource packs, read when they come into view and at most one a frame. */
final class PackIcons {
	private static final Identifier UNKNOWN = Identifier.withDefaultNamespace("textures/misc/unknown_pack.png");
	private static final int SIDE = 128;

	private record Picture(@Nullable Texture texture, Identifier id) {
	}

	private final Map<String, Picture> pictures = new HashMap<>();
	private boolean read;
	private int made;

	void nextFrame() {
		read = false;
	}

	Identifier of(@Nullable Pack pack) {
		if (pack == null) {
			return UNKNOWN;
		}
		Picture found = pictures.get(pack.getId());
		if (found == null) {
			if (read) {
				return UNKNOWN;
			}
			read = true;
			found = load(pack);
			pictures.put(pack.getId(), found);
		}
		return found.id;
	}

	private Picture load(Pack pack) {
		try (NativeImage full = Game.packPicture(pack)) {
			if (full != null) {
				NativeImage small = new NativeImage(SIDE, SIDE, false);
				full.resizeSubRectTo(0, 0, full.getWidth(), full.getHeight(), small);
				boolean pixels = full.getWidth() < SIDE;
				Texture texture = new Texture("pack icon", small, pixels ? FilterMode.NEAREST : FilterMode.LINEAR);
				Identifier id = LumaClient.id("pack_icon/" + made++);
				texture.showAs(id);
				return new Picture(texture, id);
			}
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.debug("Could not read the picture of {}", pack.getId(), e);
		}
		return new Picture(null, UNKNOWN);
	}

	void close() {
		for (Picture picture : pictures.values()) {
			if (picture.texture != null) {
				picture.texture.close();
			}
		}
		pictures.clear();
	}
}
