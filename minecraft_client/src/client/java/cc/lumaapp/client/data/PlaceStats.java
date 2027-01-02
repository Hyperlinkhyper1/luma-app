package cc.lumaapp.client.data;

import cc.lumaapp.client.LumaClient;
import java.io.IOException;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import net.minecraft.client.Minecraft;
import net.minecraft.nbt.CompoundTag;
import net.minecraft.nbt.NbtAccounter;
import net.minecraft.nbt.NbtIo;
import net.minecraft.util.Util;

/** The player's statistics in one world or on one server. {@code stats} is {@link WorldStats#NONE} when none are known. */
public record PlaceStats(String name, boolean server, WorldStats stats) {
	private record World(PlaceStats place, long lastPlayed) {
	}

	/** Every world of this instance, last played first, and then the servers in the order of the server list. */
	public static CompletableFuture<List<PlaceStats>> load() {
		Minecraft minecraft = Minecraft.getInstance();
		Path saves = minecraft.getLevelSource().getBaseDir();
		Set<UUID> players = LauncherStats.players(LauncherInfo.get().launcher, minecraft.getUser().getProfileId());
		List<ServerStats.Server> servers = ServerStats.listed(minecraft);
		return CompletableFuture.supplyAsync(() -> {
			List<World> worlds = new ArrayList<>();
			WorldStats.eachWorld(saves, folder -> worlds.add(world(folder, players)));
			worlds.sort(Comparator.comparingLong(World::lastPlayed).reversed());
			List<PlaceStats> places = new ArrayList<>();
			worlds.forEach(world -> places.add(world.place));
			places.addAll(ServerStats.read(servers, players));
			return places;
		}, Util.ioPool());
	}

	private static World world(Path folder, Set<UUID> players) {
		String name = folder.getFileName().toString();
		long lastPlayed = 0;
		try {
			CompoundTag data = NbtIo.readCompressed(folder.resolve("level.dat"), NbtAccounter.unlimitedHeap()).getCompoundOrEmpty("Data");
			String own = data.getStringOr("LevelName", "");
			name = own.isBlank() ? name : own;
			lastPlayed = data.getLongOr("LastPlayed", 0);
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.warn("Could not read the name of {}", folder, e);
		}
		return new World(new PlaceStats(name, false, WorldStats.of(folder, players)), lastPlayed);
	}
}
