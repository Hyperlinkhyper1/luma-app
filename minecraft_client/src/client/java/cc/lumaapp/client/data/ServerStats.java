package cc.lumaapp.client.data;

import cc.lumaapp.client.LumaClient;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import it.unimi.dsi.fastutil.objects.Object2IntMap;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.DirectoryStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.ArrayList;
import java.util.Collection;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;
import net.minecraft.client.Minecraft;
import net.minecraft.client.multiplayer.ServerData;
import net.minecraft.client.multiplayer.ServerList;
import net.minecraft.core.Registry;
import net.minecraft.core.registries.BuiltInRegistries;
import net.minecraft.network.protocol.game.ServerboundClientCommandPacket;
import net.minecraft.resources.Identifier;
import net.minecraft.stats.Stat;
import net.minecraft.stats.StatType;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/**
 * A server keeps the statistics itself and only tells them when asked, which
 * Minecraft does when its stats screen opens. So luma asks once a minute while
 * the player is on one and keeps the answer on this computer, a file for each
 * server. Nothing of it goes anywhere else.
 */
public final class ServerStats {
	private static final long FIRST_AFTER = 5_000;
	private static final long EVERY = 60_000;
	private static final long ANSWER_WITHIN = 3_000;

	record Server(String name, String address) {
	}

	private static @Nullable Object connection;
	private static long askAt;
	private static long keepAt;

	private ServerStats() {
	}

	/** Runs once a frame while a world is on screen. */
	public static void frame(Minecraft minecraft) {
		ServerData server = minecraft.getCurrentServer();
		var listener = minecraft.getConnection();
		if (server == null || listener == null || minecraft.player == null || minecraft.hasSingleplayerServer() || server.isLan()) {
			connection = null;
			return;
		}
		long now = Util.getMillis();
		if (connection != listener) {
			connection = listener;
			askAt = now + FIRST_AFTER;
			keepAt = Long.MAX_VALUE;
		}
		if (now >= askAt) {
			askAt = now + EVERY;
			keepAt = now + ANSWER_WITHIN;
			listener.send(new ServerboundClientCommandPacket(ServerboundClientCommandPacket.Action.REQUEST_STATS));
		}
		if (now >= keepAt) {
			keepAt = Long.MAX_VALUE;
			JsonObject stats = json(minecraft.player.getStats().stats);
			if (!stats.isEmpty()) {
				Server of = new Server(server.name, address(server));
				UUID player = minecraft.getUser().getProfileId();
				Util.ioPool().execute(() -> keep(of, player, stats));
			}
		}
	}

	private static String address(ServerData server) {
		return (server.ip == null || server.ip.isBlank() ? server.name : server.ip).toLowerCase(Locale.ROOT);
	}

	private static JsonObject json(Object2IntMap<Stat<?>> counts) {
		JsonObject stats = new JsonObject();
		synchronized (counts) {
			for (Object2IntMap.Entry<Stat<?>> entry : counts.object2IntEntrySet()) {
				Identifier kind = BuiltInRegistries.STAT_TYPE.getKey(entry.getKey().getType());
				Identifier id = id(entry.getKey());
				if (kind != null && id != null) {
					if (!stats.has(kind.toString())) {
						stats.add(kind.toString(), new JsonObject());
					}
					stats.getAsJsonObject(kind.toString()).addProperty(id.toString(), entry.getIntValue());
				}
			}
		}
		return stats;
	}

	private static <T> @Nullable Identifier id(Stat<T> stat) {
		StatType<T> type = stat.getType();
		Registry<T> registry = type.getRegistry();
		return registry.getKey(stat.getValue());
	}

	private static Path folder() {
		return Minecraft.getInstance().gameDirectory.toPath().resolve("config/luma-server-stats");
	}

	private static Path file(String address) {
		UUID name = UUID.nameUUIDFromBytes(address.getBytes(StandardCharsets.UTF_8));
		return folder().resolve(name + ".json");
	}

	/**
	 * A network of servers counts on each of them apart, behind one address. The
	 * one the player spent the most time on is kept, so a visit to the lobby
	 * doesn't replace it.
	 */
	private static synchronized void keep(Server server, UUID player, JsonObject stats) {
		Path file = file(server.address);
		try {
			JsonObject saved = Files.exists(file) ? parse(file) : null;
			JsonObject players = saved == null ? null : saved.getAsJsonObject("players");
			if (players == null) {
				players = new JsonObject();
			}
			if (WorldStats.of(players.getAsJsonObject(player.toString())).ticks() > WorldStats.of(stats).ticks()) {
				return;
			}
			players.add(player.toString(), stats);
			JsonObject next = new JsonObject();
			next.addProperty("name", server.name);
			next.addProperty("address", server.address);
			next.add("players", players);
			Files.createDirectories(folder());
			Path fresh = file.resolveSibling(file.getFileName() + ".new");
			Files.writeString(fresh, next.toString());
			Files.move(fresh, file, StandardCopyOption.REPLACE_EXISTING);
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.warn("Could not keep the statistics of a server", e);
		}
	}

	/** Null when the file can't be understood, so that a new one takes its place. */
	private static @Nullable JsonObject parse(Path file) throws IOException {
		try {
			return JsonParser.parseString(Files.readString(file)).getAsJsonObject();
		} catch (com.google.gson.JsonParseException | IllegalStateException e) {
			LumaClient.LOGGER.warn("Could not read {}", file, e);
			return null;
		}
	}

	/** The servers in Minecraft's own list. */
	static List<Server> listed(Minecraft minecraft) {
		ServerList list = new ServerList(minecraft);
		list.load();
		List<Server> servers = new ArrayList<>();
		for (int i = 0; i < list.size(); i++) {
			servers.add(new Server(list.get(i).name, address(list.get(i))));
		}
		return servers;
	}

	/** Those servers and the ones that were played on without being in the list. */
	static List<PlaceStats> read(List<Server> listed, Collection<UUID> players) {
		Map<String, PlaceStats> places = new LinkedHashMap<>();
		for (Server server : listed) {
			places.putIfAbsent(server.address, new PlaceStats(server.name, true, WorldStats.NONE));
		}
		if (Files.isDirectory(folder())) {
			try (DirectoryStream<Path> files = Files.newDirectoryStream(folder(), "*.json")) {
				for (Path file : files) {
					read(file, players, places);
				}
			} catch (IOException | java.nio.file.DirectoryIteratorException e) {
				LumaClient.LOGGER.warn("Could not look through the statistics of servers", e);
			}
		}
		return List.copyOf(places.values());
	}

	private static void read(Path file, Collection<UUID> players, Map<String, PlaceStats> into) {
		try {
			JsonObject saved = parse(file);
			if (saved == null) {
				return;
			}
			WorldStats sum = WorldStats.NONE;
			JsonObject of = saved.getAsJsonObject("players");
			for (UUID player : players) {
				sum = sum.plus(WorldStats.of(of.getAsJsonObject(player.toString())));
			}
			String address = saved.get("address").getAsString();
			PlaceStats listed = into.get(address);
			into.put(address, new PlaceStats(listed == null ? saved.get("name").getAsString() : listed.name(), true, sum));
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.warn("Could not read {}", file, e);
		}
	}
}
