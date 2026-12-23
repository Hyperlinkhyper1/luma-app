package cc.lumaapp.client.data;

import cc.lumaapp.client.LumaClient;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import java.io.IOException;
import java.io.Reader;
import java.nio.file.DirectoryStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.function.Consumer;
import net.minecraft.client.Minecraft;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/** The player's own statistics, added up over singleplayer worlds. */
public record WorldStats(
	int worlds, long ticks, long centimetres, long mined, long crafted, long kills, long deaths, long jumps, long bred, long fish
) {
	public static final WorldStats NONE = new WorldStats(0, 0, 0, 0, 0, 0, 0, 0, 0, 0);

	/** Every world of this instance. */
	public static CompletableFuture<WorldStats> load() {
		Minecraft minecraft = Minecraft.getInstance();
		Path saves = minecraft.getLevelSource().getBaseDir();
		List<UUID> player = List.of(minecraft.getUser().getProfileId());
		return CompletableFuture.supplyAsync(() -> {
			WorldStats[] sum = {NONE};
			eachWorld(saves, world -> sum[0] = sum[0].plus(of(world, player)));
			return sum[0];
		}, Util.ioPool());
	}

	static void eachWorld(Path saves, Consumer<Path> action) {
		if (!Files.isDirectory(saves)) {
			return;
		}
		try (DirectoryStream<Path> folders = Files.newDirectoryStream(saves, Files::isDirectory)) {
			for (Path world : folders) {
				if (Files.exists(world.resolve("level.dat"))) {
					action.accept(world);
				}
			}
		} catch (IOException | java.nio.file.DirectoryIteratorException e) {
			LumaClient.LOGGER.warn("Could not look through the worlds in {}", saves, e);
		}
	}

	/** One world, with what each of the players did in it. */
	static WorldStats of(Path world, Collection<UUID> players) {
		WorldStats sum = new WorldStats(1, 0, 0, 0, 0, 0, 0, 0, 0, 0);
		for (UUID player : players) {
			for (String place : new String[] {"stats", "players/stats"}) {
				Path file = world.resolve(place).resolve(player + ".json");
				if (Files.isRegularFile(file)) {
					sum = sum.plus(read(file));
					break;
				}
			}
		}
		return sum;
	}

	public WorldStats plus(WorldStats other) {
		return new WorldStats(
			worlds + other.worlds, ticks + other.ticks, centimetres + other.centimetres, mined + other.mined,
			crafted + other.crafted, kills + other.kills, deaths + other.deaths, jumps + other.jumps,
			bred + other.bred, fish + other.fish);
	}

	private static WorldStats read(Path file) {
		try (Reader reader = Files.newBufferedReader(file)) {
			JsonObject stats = JsonParser.parseReader(reader).getAsJsonObject().getAsJsonObject("stats");
			if (stats == null) {
				return NONE;
			}
			JsonObject custom = stats.getAsJsonObject("minecraft:custom");
			if (custom == null) {
				custom = new JsonObject();
			}
			long distance = 0;
			for (Map.Entry<String, JsonElement> entry : custom.entrySet()) {
				if (entry.getKey().endsWith("_one_cm") && !entry.getKey().equals("minecraft:fall_one_cm")) {
					distance += entry.getValue().getAsLong();
				}
			}
			return new WorldStats(
				0, value(custom, "play_time") + value(custom, "play_one_minute"), distance,
				sum(stats.getAsJsonObject("minecraft:mined")), sum(stats.getAsJsonObject("minecraft:crafted")),
				value(custom, "mob_kills"), value(custom, "deaths"), value(custom, "jump"),
				value(custom, "animals_bred"), value(custom, "fish_caught"));
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.warn("Could not read {}", file, e);
			return NONE;
		}
	}

	private static long value(JsonObject custom, String name) {
		JsonElement value = custom.get("minecraft:" + name);
		return value == null ? 0 : value.getAsLong();
	}

	private static long sum(@Nullable JsonObject counts) {
		long sum = 0;
		if (counts != null) {
			for (JsonElement value : counts.asMap().values()) {
				sum += value.getAsLong();
			}
		}
		return sum;
	}
}
