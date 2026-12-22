package cc.lumaapp.client.data;

import cc.lumaapp.client.LumaClient;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import java.io.IOException;
import java.io.Reader;
import java.nio.file.DirectoryStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import net.minecraft.client.Minecraft;
import net.minecraft.util.Util;

/** The player's own statistics, added up over every singleplayer world of this instance. */
public record WorldStats(int worlds, long ticks, long centimetres, long mined, long kills, long deaths, long jumps) {
	public static CompletableFuture<WorldStats> load() {
		Minecraft minecraft = Minecraft.getInstance();
		Path saves = minecraft.getLevelSource().getBaseDir();
		UUID player = minecraft.getUser().getProfileId();
		return CompletableFuture.supplyAsync(() -> read(saves, player), Util.ioPool());
	}

	static WorldStats read(Path saves, UUID player) {
		int worlds = 0;
		long[] sums = new long[6];
		if (Files.isDirectory(saves)) {
			try (DirectoryStream<Path> folders = Files.newDirectoryStream(saves, Files::isDirectory)) {
				for (Path world : folders) {
					if (!Files.exists(world.resolve("level.dat"))) {
						continue;
					}
					worlds++;
					for (String place : new String[] {"stats", "players/stats"}) {
						Path file = world.resolve(place).resolve(player + ".json");
						if (Files.isRegularFile(file)) {
							add(file, sums);
							break;
						}
					}
				}
			} catch (IOException e) {
				LumaClient.LOGGER.warn("Could not look through the worlds", e);
			}
		}
		return new WorldStats(worlds, sums[0], sums[1], sums[2], sums[3], sums[4], sums[5]);
	}

	private static void add(Path file, long[] sums) {
		try (Reader reader = Files.newBufferedReader(file)) {
			JsonObject stats = JsonParser.parseReader(reader).getAsJsonObject().getAsJsonObject("stats");
			if (stats == null) {
				return;
			}
			JsonObject custom = stats.getAsJsonObject("minecraft:custom");
			if (custom != null) {
				for (Map.Entry<String, com.google.gson.JsonElement> entry : custom.entrySet()) {
					long value = entry.getValue().getAsLong();
					switch (entry.getKey()) {
						case "minecraft:play_time", "minecraft:play_one_minute" -> sums[0] += value;
						case "minecraft:mob_kills" -> sums[3] += value;
						case "minecraft:deaths" -> sums[4] += value;
						case "minecraft:jump" -> sums[5] += value;
						default -> {
							if (entry.getKey().endsWith("_one_cm") && !entry.getKey().equals("minecraft:fall_one_cm")) {
								sums[1] += value;
							}
						}
					}
				}
			}
			JsonObject mined = stats.getAsJsonObject("minecraft:mined");
			if (mined != null) {
				for (var value : mined.asMap().values()) {
					sums[2] += value.getAsLong();
				}
			}
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.warn("Could not read {}", file, e);
		}
	}
}
