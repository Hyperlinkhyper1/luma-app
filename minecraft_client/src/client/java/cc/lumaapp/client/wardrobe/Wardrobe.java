package cc.lumaapp.client.wardrobe;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.data.LauncherInfo;
import com.google.gson.JsonArray;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.attribute.FileTime;
import java.util.Arrays;
import java.util.List;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/**
 * What the player put on in the launcher's wardrobe, and the emotes on their
 * wheel. The launcher replaces the file whole, so a change shows in a running
 * game. {@link OtherPlayers} shows it to others.
 */
public final class Wardrobe {
	public static final int WHEEL_SIZE = 8;
	private static final long LOOK_EVERY = 1000;

	private static volatile Wardrobe current = new Wardrobe(List.of(), List.of());
	private static volatile boolean looking;
	private static @Nullable FileTime seen;
	private static long lookedAt;

	private final List<Worn> worn;
	private final List<@Nullable String> wheel;

	private Wardrobe(List<Worn> worn, List<@Nullable String> wheel) {
		this.worn = worn;
		this.wheel = wheel;
	}

	/** Everything that is worn, or nothing when the player turned cosmetics off. */
	static List<Worn> worn() {
		return ClientConfig.get().cosmetics ? current.worn : List.of();
	}

	/** {@link #worn} the way it is saved and sent. */
	static JsonObject toShare() {
		JsonObject places = new JsonObject();
		for (Worn worn : worn()) {
			JsonObject item = new JsonObject();
			item.addProperty("id", worn.cosmetic().id);
			item.addProperty("variant", worn.variant());
			places.add(worn.cosmetic().slot.id(), item);
		}
		return places;
	}

	/** The emote in each place, clockwise from the top. Null where there is none. */
	public static @Nullable Emote[] wheel() {
		@Nullable Emote[] emotes = new Emote[WHEEL_SIZE];
		List<@Nullable String> wheel = current.wheel;
		for (int i = 0; i < WHEEL_SIZE && i < wheel.size(); i++) {
			emotes[i] = wheel.get(i) == null ? null : Catalogue.get().emotes.get(wheel.get(i));
		}
		return emotes;
	}

	/** Looks now and then whether the launcher changed something. The disk is never read on the game's own thread. */
	public static void poll() {
		long now = Util.getMillis();
		if (looking || now - lookedAt < LOOK_EVERY) {
			return;
		}
		lookedAt = now;
		String path = LauncherInfo.get().wardrobe;
		if (path == null || path.isBlank()) {
			return;
		}
		looking = true;
		Util.ioPool().execute(() -> {
			try {
				look(Path.of(path));
			} finally {
				looking = false;
			}
		});
	}

	private static void look(Path file) {
		try {
			if (!Files.exists(file)) {
				return;
			}
			FileTime changed = Files.getLastModifiedTime(file);
			if (!changed.equals(seen)) {
				seen = changed;
				current = read(JsonParser.parseString(Files.readString(file)).getAsJsonObject());
			}
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.warn("Could not read the wardrobe", e);
		}
	}

	private static Wardrobe read(JsonObject json) throws IOException {
		List<Worn> worn = List.of();
		String active = json.get("active").getAsString();
		for (JsonElement element : json.getAsJsonArray("outfits")) {
			JsonObject outfit = element.getAsJsonObject();
			if (!outfit.get("id").getAsString().equals(active)) {
				continue;
			}
			worn = Worn.readAll(outfit.getAsJsonObject("worn"));
		}
		@Nullable String[] wheel = new String[WHEEL_SIZE];
		JsonArray places = json.getAsJsonArray("wheel");
		for (int i = 0; places != null && i < WHEEL_SIZE && i < places.size(); i++) {
			wheel[i] = places.get(i).isJsonNull() ? null : places.get(i).getAsString();
		}
		return new Wardrobe(worn, Arrays.asList(wheel));
	}
}
