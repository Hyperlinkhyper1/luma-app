package cc.lumaapp.client.wardrobe;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.data.LauncherInfo;
import com.google.gson.JsonArray;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import java.io.IOException;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.TimeUnit;
import java.util.function.Consumer;
import net.minecraft.client.Minecraft;
import net.minecraft.client.User;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/**
 * Lets players of the Luma Client see each other's emotes the moment they
 * start. While others are near, a line to luma's server is open. The player's
 * emote goes only to who is around them, and to someone who walks up halfway.
 */
public final class SharedEmotes {
	private static final long LOOK_EVERY = 250;
	private static final long ALONE_FOR = 30_000;
	private static final long AFTER_TROUBLE = 5_000;
	private static final long LONGEST_WAIT = 600_000;
	/** A line that held this long was not trouble, so the next one is tried soon. */
	private static final long HELD_WELL = 60_000;
	private static final int MOST_AT_ONCE = 600;

	/** An open connection. */
	interface Line {
		void send(String message);

		void close();

		boolean isOver();
	}

	/** Opens a line, or answers null when there is none to be had for now. */
	interface Lines {
		@Nullable Line open(User user, Consumer<String> heard) throws IOException, InterruptedException;
	}

	/** Replaced by tests. */
	static Lines lines = SharedEmotes::dial;

	/** Someone else's emote. {@code stoppedAt} is 0 while it goes on. */
	private record Performance(Emote emote, long startedAt, long heardAt, long stoppedAt) {
		long endsAt() {
			long end = emote.loops ? Long.MAX_VALUE : startedAt + (long) (emote.length * 1000);
			return stoppedAt == 0 ? end : Math.min(end, stoppedAt);
		}

		boolean isOver(long now) {
			return now - endsAt() > Emotes.EASING * 1000;
		}

		@Nullable EmotePose pose(long now) {
			long end = endsAt();
			return now <= end
				? EmotePose.of(emote, (now - startedAt) / 1000.0, (now - heardAt) / 1000F / Emotes.EASING)
				: EmotePose.of(emote, (end - startedAt) / 1000.0, 1 - (now - end) / 1000F / Emotes.EASING);
		}
	}

	private static final Map<UUID, Performance> performances = new ConcurrentHashMap<>();

	private static @Nullable Line line;
	private static boolean dialing;
	private static long openedAt;
	private static long dialAt;
	private static long lookAt;
	private static long metAt;
	private static long wait = AFTER_TROUBLE;
	private static volatile long frameAt;

	/** Who knows about the emote with number {@link #toldRun}. */
	private static final Set<UUID> told = new HashSet<>();
	private static int toldRun;

	private SharedEmotes() {
	}

	/** What a player other than this one is doing. */
	static @Nullable EmotePose poseOf(UUID player) {
		Performance performance = performances.get(player);
		return performance == null ? null : performance.pose(Util.getMillis());
	}

	/** Runs once a frame while a world is on screen. */
	public static void frame(Minecraft minecraft) {
		long now = Util.getMillis();
		frameAt = now;
		Emote playing = Emotes.playing();
		boolean news = playing == null ? !told.isEmpty() : Emotes.run() != toldRun;
		if (now < lookAt && !news) {
			return;
		}
		lookAt = now + LOOK_EVERY;
		performances.values().removeIf(performance -> performance.isOver(now));
		if (!ClientConfig.get().shareCosmetics || minecraft.level == null || LauncherInfo.get().cosmeticsPass.isBlank()) {
			hangUp();
			return;
		}
		Set<UUID> around = OtherPlayers.around(minecraft, minecraft.getUser().getProfileId());
		if (!around.isEmpty()) {
			metAt = now;
		}
		if (line != null && line.isOver()) {
			wait = now - openedAt > HELD_WELL ? AFTER_TROUBLE : Math.min(LONGEST_WAIT, wait * 2);
			dialAt = now + wait;
			hangUp();
		}
		if (line == null) {
			toldRun = Emotes.run();
			if (!around.isEmpty() && !dialing && now >= dialAt) {
				open(minecraft);
			}
			return;
		}
		if (now - metAt > ALONE_FOR) {
			hangUp();
			return;
		}
		tell(line, playing, around);
	}

	private static void tell(Line line, @Nullable Emote playing, Set<UUID> around) {
		if (playing == null) {
			if (!told.isEmpty()) {
				told.clear();
				line.send("{\"stop\":true}");
			}
			return;
		}
		if (Emotes.run() != toldRun) {
			toldRun = Emotes.run();
			told.clear();
		}
		JsonArray to = new JsonArray();
		for (UUID player : around) {
			if (told.add(player)) {
				to.add(player.toString());
			}
		}
		if (!to.isEmpty()) {
			JsonObject message = new JsonObject();
			message.addProperty("emote", playing.id);
			message.addProperty("at", Emotes.playedFor());
			message.add("to", to);
			line.send(message.toString());
		}
	}

	private static void open(Minecraft minecraft) {
		dialing = true;
		User user = minecraft.getUser();
		Util.ioPool().execute(() -> {
			Line opened = null;
			try {
				opened = lines.open(user, SharedEmotes::heard);
			} catch (IOException | RuntimeException e) {
				LumaClient.LOGGER.info("Could not share emotes, trying again later: {}", e.toString());
			} catch (InterruptedException e) {
				Thread.currentThread().interrupt();
			}
			Line result = opened;
			minecraft.execute(() -> opened(result));
		});
	}

	private static void opened(@Nullable Line opened) {
		long now = Util.getMillis();
		dialing = false;
		told.clear();
		line = opened;
		if (opened == null) {
			dialAt = now + wait;
			wait = Math.min(LONGEST_WAIT, wait * 2);
		} else {
			openedAt = now;
			watch(opened);
		}
	}

	/** No frames come from the main menu, so there the line would stay open. */
	private static void watch(Line watched) {
		CompletableFuture.delayedExecutor(10, TimeUnit.SECONDS, Util.ioPool()).execute(() -> {
			if (watched.isOver()) {
				return;
			}
			if (Util.getMillis() - frameAt > ALONE_FOR) {
				Minecraft.getInstance().execute(SharedEmotes::hangUp);
			} else {
				watch(watched);
			}
		});
	}

	private static void hangUp() {
		told.clear();
		toldRun = Emotes.run();
		performances.clear();
		if (line != null) {
			line.close();
			line = null;
		}
	}

	private static void heard(String message) {
		JsonObject json = JsonParser.parseString(message).getAsJsonObject();
		String id = json.get("player").getAsString();
		UUID player = new UUID(Long.parseUnsignedLong(id, 0, 16, 16), Long.parseUnsignedLong(id, 16, 32, 16));
		long now = Util.getMillis();
		if (json.has("stop")) {
			performances.computeIfPresent(player, (key, going) ->
				going.stoppedAt != 0 ? going : new Performance(going.emote, going.startedAt, going.heardAt, now));
			return;
		}
		Emote emote = Catalogue.get().emotes.get(json.get("emote").getAsString());
		if (emote != null && (performances.size() < MOST_AT_ONCE || performances.containsKey(player))) {
			performances.put(player, new Performance(emote, now - (long) (json.get("at").getAsDouble() * 1000), now, 0));
		}
	}

	private static @Nullable Line dial(User user, Consumer<String> heard) throws IOException, InterruptedException {
		SharingServer server = SharingServer.open();
		SharingServer.Wearer wearer = server == null ? null : OtherPlayers.wearer(server, user);
		if (wearer == null) {
			return null;
		}
		try {
			return server.live(wearer, heard);
		} catch (SharingServer.Refused e) {
			OtherPlayers.refused(wearer, e);
			throw e;
		}
	}
}
