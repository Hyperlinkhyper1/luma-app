package cc.lumaapp.client.wardrobe;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.data.LauncherInfo;
import com.google.gson.JsonArray;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParseException;
import com.google.gson.JsonParser;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.nio.file.attribute.FileTime;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collection;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.locks.LockSupport;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/**
 * What the player put on in the launcher's wardrobe or in the main menu, and
 * the emotes on their wheel. The launcher and the game both replace the file
 * whole and read it again before they change it, so a change on either side
 * shows on the other. {@link OtherPlayers} shows it to others.
 */
public final class Wardrobe {
	public static final int WHEEL_SIZE = 8;
	public static final float FACE_STEP = 0.5F;
	private static final long LOOK_EVERY = 1000;

	private static volatile Wardrobe current = new Wardrobe(List.of(), List.of());
	private static volatile boolean looking;
	private static @Nullable FileTime seen;
	private static @Nullable FileTime seenOwned;
	private static volatile Set<String> owned = Set.of();
	/** Changes that are not on disk yet. Until they are, the file is behind. */
	private static final AtomicInteger unsaved = new AtomicInteger();
	private static CompletableFuture<Void> saving = CompletableFuture.completedFuture(null);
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

	/** What is worn in a place. */
	public static @Nullable Worn wornOn(Slot slot) {
		return worn().stream().filter(worn -> worn.cosmetic().slot == slot).findFirst().orElse(null);
	}

	/** What there is to put on: everything the player owns, and what they wear. */
	public static List<Cosmetic> choices() {
		Set<String> ids = owned;
		return Catalogue.get().cosmetics.values().stream().filter(cosmetic -> {
			Worn worn = wornOn(cosmetic.slot);
			return ids.contains(cosmetic.id) || worn != null && worn.cosmetic() == cosmetic;
		}).toList();
	}

	public static boolean owns(Cosmetic cosmetic) {
		return owned.contains(cosmetic.id);
	}

	/** What the player has on, with other things in their places to try. */
	public static List<Worn> wornWith(Collection<Worn> tried) {
		List<Worn> outfit = new ArrayList<>(worn());
		outfit.removeIf(worn -> tried.stream().anyMatch(other -> other.cosmetic().slot == worn.cosmetic().slot));
		outfit.addAll(tried);
		return outfit;
	}

	/** Something was just bought. The launcher's list says so as well in a moment. */
	static void bought(String id) {
		Set<String> ids = new HashSet<>(owned);
		ids.add(id);
		owned = Set.copyOf(ids);
	}

	/** Puts something on, in place of what was there. Gloves keep their hand and simple face items keep their height. */
	public static void wear(Cosmetic cosmetic, String variant) {
		Worn before = wornOn(cosmetic.slot);
		boolean same = before != null && before.cosmetic() == cosmetic;
		wear(cosmetic, variant, same ? before.hand() : null, same ? before.offset() : 0);
	}

	/** Moves gloves from both hands to the right one, then to the left one and back. */
	public static void nextHand(Worn gloves) {
		Bone next = gloves.hand() == null ? Bone.RIGHT_ARM : gloves.hand() == Bone.RIGHT_ARM ? Bone.LEFT_ARM : null;
		wear(gloves.cosmetic(), gloves.variant(), next, 0);
	}

	/** Moves a simple face item up or down along the head. */
	public static void moveFace(Worn item, float by) {
		if (!item.cosmetic().movable()) {
			return;
		}
		float next = Math.round((item.offset() + by) * 100) / 100.0F;
		wear(item.cosmetic(), item.variant(), item.hand(), item.cosmetic().clampOffset(next));
	}

	/** Puts a simple face item back at its default height. */
	public static void resetFace(Worn item) {
		if (!item.cosmetic().movable()) {
			return;
		}
		wear(item.cosmetic(), item.variant(), item.hand(), 0);
	}

	private static void wear(Cosmetic cosmetic, String variant, @Nullable Bone hand, float offset) {
		try {
			Worn worn = Worn.of(cosmetic, variant, hand, offset);
			if (!ClientConfig.get().cosmetics) {
				ClientConfig.get().cosmetics = true;
				ClientConfig.save();
			}
			change(cosmetic.slot, worn);
		} catch (IOException e) {
			LumaClient.LOGGER.warn("Could not put on {}", cosmetic.id, e);
		}
	}

	public static void takeOff(Slot slot) {
		change(slot, null);
	}

	/** Shows a change right away and saves it after the ones before it. */
	private static void change(Slot slot, @Nullable Worn worn) {
		String path = LauncherInfo.get().wardrobe;
		if (path == null || path.isBlank()) {
			return;
		}
		unsaved.incrementAndGet();
		List<Worn> outfit = new ArrayList<>(current.worn);
		outfit.removeIf(other -> other.cosmetic().slot == slot);
		if (worn != null) {
			outfit.add(worn);
		}
		current = new Wardrobe(List.copyOf(outfit), current.wheel);
		saving = saving.thenRunAsync(() -> save(Path.of(path), slot, worn), Util.ioPool());
	}

	private static synchronized void save(Path file, Slot slot, @Nullable Worn worn) {
		try {
			JsonObject json = JsonParser.parseString(Files.readString(file)).getAsJsonObject();
			JsonObject places = activeOutfit(json).getAsJsonObject("worn");
			if (worn == null) {
				places.remove(slot.id());
			} else {
				places.add(slot.id(), worn.toJson());
			}
			Path fresh = file.resolveSibling(file.getFileName() + ".game");
			Files.writeString(fresh, json.toString());
			replace(fresh, file);
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.warn("Could not save the wardrobe", e);
		} finally {
			unsaved.decrementAndGet();
		}
	}

	/** Windows refuses while the launcher is reading the file, which takes a moment at most. */
	private static void replace(Path fresh, Path file) throws IOException {
		for (int tries = 1; ; tries++) {
			try {
				Files.move(fresh, file, StandardCopyOption.REPLACE_EXISTING);
				return;
			} catch (IOException e) {
				if (tries == 5) {
					Files.deleteIfExists(fresh);
					throw e;
				}
				LockSupport.parkNanos(40_000_000);
			}
		}
	}

	/** {@link #worn} the way it is saved and sent. */
	static JsonObject toShare() {
		JsonObject places = new JsonObject();
		for (Worn worn : worn()) {
			places.add(worn.cosmetic().slot.id(), worn.toJson());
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
		String owns = LauncherInfo.get().wardrobeOwned;
		looking = true;
		Util.ioPool().execute(() -> {
			try {
				look(Path.of(path));
				if (owns != null && !owns.isBlank()) {
					lookOwned(Path.of(owns));
				}
			} finally {
				looking = false;
			}
		});
	}

	private static void lookOwned(Path file) {
		try {
			if (!Files.exists(file)) {
				return;
			}
			FileTime changed = Files.getLastModifiedTime(file);
			if (!changed.equals(seenOwned)) {
				Set<String> ids = new HashSet<>();
				JsonParser.parseString(Files.readString(file)).getAsJsonObject().getAsJsonArray("owned")
					.forEach(id -> ids.add(id.getAsString()));
				owned = Set.copyOf(ids);
				seenOwned = changed;
			}
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.warn("Could not read which cosmetics are owned", e);
		}
	}

	private static synchronized void look(Path file) {
		try {
			if (unsaved.get() > 0 || !Files.exists(file)) {
				return;
			}
			FileTime changed = Files.getLastModifiedTime(file);
			if (!changed.equals(seen)) {
				seen = changed;
				Wardrobe read = read(JsonParser.parseString(Files.readString(file)).getAsJsonObject());
				// Something put on in the meantime is newer; the file is looked at again once that is saved.
				if (unsaved.get() == 0) {
					current = read;
				}
			}
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.warn("Could not read the wardrobe", e);
		}
	}

	private static Wardrobe read(JsonObject json) throws IOException {
		List<Worn> worn = Worn.readAll(activeOutfit(json).getAsJsonObject("worn"));
		@Nullable String[] wheel = new String[WHEEL_SIZE];
		JsonArray places = json.getAsJsonArray("wheel");
		for (int i = 0; places != null && i < WHEEL_SIZE && i < places.size(); i++) {
			wheel[i] = places.get(i).isJsonNull() ? null : places.get(i).getAsString();
		}
		return new Wardrobe(worn, Arrays.asList(wheel));
	}

	private static JsonObject activeOutfit(JsonObject json) {
		String active = json.get("active").getAsString();
		for (JsonElement outfit : json.getAsJsonArray("outfits")) {
			if (outfit.getAsJsonObject().get("id").getAsString().equals(active)) {
				return outfit.getAsJsonObject();
			}
		}
		throw new JsonParseException("No outfit is called " + active);
	}
}
