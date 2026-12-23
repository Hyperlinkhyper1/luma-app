package cc.lumaapp.client.wardrobe;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.data.LauncherInfo;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.mojang.authlib.exceptions.AuthenticationException;
import java.io.IOException;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import net.minecraft.client.Minecraft;
import net.minecraft.client.User;
import net.minecraft.client.player.AbstractClientPlayer;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/**
 * Lets players of the Luma Client see each other's outfits. While others are
 * near, their outfits are asked for and the player's own is kept up to date for
 * them. Alone, or with sharing off, the game sends nothing.
 */
public final class OtherPlayers {
	private static final long EVERY = 10_000;
	/** Someone new is not left undressed until the next time. */
	private static final long SOONEST = 1_000;
	private static final long AFTER_TROUBLE = 30_000;
	private static final long LONGEST_WAIT = 600_000;
	private static final int MOST_AT_ONCE = 150;
	private static final int MOST_REMEMBERED = 600;
	/** The server forgets an outfit after a while, so it is sent again before that. In microseconds, like a revision. */
	private static final long SENT_AGAIN_AFTER = 30L * 24 * 60 * 60 * 1_000_000;

	private record Outfit(long revision, List<Worn> worn) {
	}

	private static final Map<UUID, Outfit> outfits = new ConcurrentHashMap<>();
	private static volatile Set<UUID> asked = Set.of();
	private static volatile boolean busy;
	private static volatile long nextAt;
	private static volatile long refreshAt;
	private static volatile long proveAt;
	private static long wait = AFTER_TROUBLE;

	/** The player's own outfit on the server, and the last one sent. It may leave things out, so they can differ. */
	private static volatile JsonObject onServer = new JsonObject();
	private static volatile long ownRevision;
	private static volatile @Nullable JsonObject sent;
	private static SharingServer.@Nullable Wearer wearer;

	private OtherPlayers() {
	}

	/** What a player other than this one wears. */
	static List<Worn> wornBy(UUID player) {
		Outfit outfit = ClientConfig.get().shareCosmetics ? outfits.get(player) : null;
		return outfit == null ? List.of() : outfit.worn;
	}

	/** Runs once a frame while a world is on screen. */
	public static void frame(Minecraft minecraft) {
		long now = Util.getMillis();
		ClientConfig config = ClientConfig.get();
		if (busy || now < nextAt || minecraft.level == null || LauncherInfo.get().cosmeticsPass.isBlank()) {
			return;
		}
		nextAt = now + SOONEST;
		boolean shares = config.shareCosmetics;
		if (!shares && !config.takeBackOutfit) {
			return;
		}
		User user = minecraft.getUser();
		Set<UUID> around = shares ? around(minecraft, user.getProfileId()) : Set.of();
		if (shares && around.isEmpty()) {
			return;
		}
		JsonObject worn = shares ? Wardrobe.toShare() : new JsonObject();
		boolean changed = sent != null && !worn.equals(sent) && now >= proveAt;
		if (now < refreshAt && !changed && asked.containsAll(around)) {
			return;
		}
		busy = true;
		Util.ioPool().execute(() -> {
			try {
				round(user, around, worn);
				asked = around;
				refreshAt = Util.getMillis() + EVERY;
				wait = AFTER_TROUBLE;
				if (!shares) {
					minecraft.execute(OtherPlayers::takenBack);
				}
			} catch (IOException | RuntimeException e) {
				LumaClient.LOGGER.info("Could not share outfits, trying again later: {}", e.toString());
				nextAt = Util.getMillis() + wait;
				wait = Math.min(LONGEST_WAIT, wait * 2);
			} catch (InterruptedException e) {
				Thread.currentThread().interrupt();
			} finally {
				busy = false;
			}
		});
	}

	/** The players in sight, except this one and those without a Minecraft account. */
	static Set<UUID> around(Minecraft minecraft, UUID self) {
		Set<UUID> around = new HashSet<>();
		for (AbstractClientPlayer player : minecraft.level.players()) {
			UUID id = player.getUUID();
			if (player != minecraft.player && !id.equals(self) && id.version() == SharingServer.REAL_ACCOUNT && around.size() < MOST_AT_ONCE) {
				around.add(id);
			}
		}
		return around;
	}

	private static void round(User user, Set<UUID> around, JsonObject worn) throws IOException, InterruptedException {
		SharingServer server = SharingServer.open();
		if (server == null) {
			outfits.clear();
			return;
		}
		if (outfits.size() > MOST_REMEMBERED) {
			outfits.keySet().retainAll(around);
		}
		String self = user.getProfileId().toString();
		JsonObject known = new JsonObject();
		known.addProperty(self, ownRevision);
		for (UUID player : around) {
			Outfit outfit = outfits.get(player);
			known.addProperty(player.toString(), outfit == null ? 0 : outfit.revision);
		}
		for (Map.Entry<String, JsonElement> change : server.changed(known).entrySet()) {
			JsonObject outfit = change.getValue().getAsJsonObject();
			long revision = outfit.get("revision").getAsLong();
			if (change.getKey().equals(self)) {
				onServer = outfit.getAsJsonObject("worn");
				ownRevision = revision;
			} else {
				outfits.put(UUID.fromString(change.getKey()), new Outfit(revision, Worn.readAll(outfit.getAsJsonObject("worn"))));
			}
		}
		publish(server, user, worn);
	}

	private static void publish(SharingServer server, User user, JsonObject worn) throws IOException, InterruptedException {
		boolean old = ownRevision > 0 && System.currentTimeMillis() * 1000 - ownRevision > SENT_AGAIN_AFTER;
		if (!old && (worn.equals(onServer) || worn.equals(sent))) {
			sent = worn;
			return;
		}
		SharingServer.Wearer proof = wearer(server, user);
		if (proof == null) {
			return;
		}
		try {
			server.wear(proof, worn);
			sent = worn;
		} catch (SharingServer.Refused e) {
			if (e.status != 403) {
				throw e;
			}
			refused(proof, e);
		}
	}

	/** Proof of who the player is, or null when there is none for now: who is not signed in to Minecraft still sees outfits. */
	static synchronized SharingServer.@Nullable Wearer wearer(SharingServer server, User user) throws IOException, InterruptedException {
		if (wearer != null && wearer.isValid()) {
			return wearer;
		}
		if (Util.getMillis() < proveAt) {
			return null;
		}
		try {
			wearer = server.prove(user);
			return wearer;
		} catch (AuthenticationException e) {
			notProven(e);
		} catch (SharingServer.Refused e) {
			if (e.status != 403) {
				throw e;
			}
			notProven(e);
		}
		return null;
	}

	/** The server did not take {@code proof}. An old one is from before the launcher's user changed, so a new one may do. */
	static synchronized void refused(SharingServer.Wearer proof, SharingServer.Refused e) {
		if (e.status != 403 || proof != wearer) {
			return;
		}
		if (proof.isNew()) {
			notProven(e);
		} else {
			wearer = null;
		}
	}

	private static void notProven(Exception e) {
		LumaClient.LOGGER.info("Other players can't see this player's outfit and emotes: {}", e.toString());
		wearer = null;
		proveAt = Util.getMillis() + LONGEST_WAIT;
	}

	/** Sharing was switched off, and the server has now forgotten the outfit. */
	private static void takenBack() {
		ClientConfig config = ClientConfig.get();
		if (!config.shareCosmetics && sent != null && sent.isEmpty()) {
			config.takeBackOutfit = false;
			ClientConfig.save();
		}
	}
}
