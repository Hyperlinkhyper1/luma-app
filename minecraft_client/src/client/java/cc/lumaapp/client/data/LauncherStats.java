package cc.lumaapp.client.data;

import cc.lumaapp.client.LumaClient;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.InvalidPathException;
import java.nio.file.Path;
import java.util.LinkedHashSet;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import net.minecraft.client.Minecraft;
import net.minecraft.nbt.NbtAccounter;
import net.minecraft.nbt.NbtIo;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/**
 * The statistics of every world in every instance of the launcher. Minecraft
 * does not keep in which game mode something was done, so a world counts as a
 * whole: under the game mode it is set to, unless the player clearly played
 * survival in it.
 */
public record LauncherStats(WorldStats survival, WorldStats creative, WorldStats total) {
	private static final int CREATIVE = 1;
	private static final int SPECTATOR = 3;
	private static final int TICKS_PER_HOUR = 72_000;
	private static final int SURVIVAL_MINED = 100;
	private static final int SURVIVAL_MINED_PER_HOUR = 60;

	/** Only the worlds of this instance. */
	public static CompletableFuture<LauncherStats> loadInstance() {
		return load(new LauncherInfo.Everything());
	}

	public static CompletableFuture<LauncherStats> load(LauncherInfo.Everything launcher) {
		Minecraft minecraft = Minecraft.getInstance();
		Path own = minecraft.getLevelSource().getBaseDir();
		UUID current = minecraft.getUser().getProfileId();
		return CompletableFuture.supplyAsync(() -> read(launcher, own, current), Util.ioPool());
	}

	private static LauncherStats read(LauncherInfo.Everything launcher, Path own, UUID current) {
		Set<UUID> players = players(launcher, current);
		// Two instances can be linked to one folder, whose worlds count once.
		Set<Path> folders = new LinkedHashSet<>();
		addFolder(folders, own);
		for (String saves : launcher.saves) {
			try {
				addFolder(folders, Path.of(saves));
			} catch (InvalidPathException e) {
				LumaClient.LOGGER.warn("Not a folder: {}", saves);
			}
		}
		WorldStats[] sums = {WorldStats.NONE, WorldStats.NONE};
		for (Path saves : folders) {
			WorldStats.eachWorld(saves, world -> {
				WorldStats stats = WorldStats.of(world, players);
				int mode = isCreative(world) && !playedAsSurvival(stats) ? 1 : 0;
				sums[mode] = sums[mode].plus(stats);
			});
		}
		return new LauncherStats(sums[0], sums[1], sums[0].plus(sums[1]));
	}

	/** The accounts whose statistics count as the player's own. */
	static Set<UUID> players(LauncherInfo.@Nullable Everything launcher, UUID current) {
		Set<UUID> players = new LinkedHashSet<>();
		players.add(current);
		if (launcher != null) {
			for (String id : launcher.players) {
				UUID player = uuid(id);
				if (player != null) {
					players.add(player);
				}
			}
		}
		return players;
	}

	private static void addFolder(Set<Path> folders, Path saves) {
		try {
			if (Files.isDirectory(saves)) {
				folders.add(saves.toRealPath());
			}
		} catch (IOException e) {
			LumaClient.LOGGER.warn("Could not open {}", saves, e);
		}
	}

	/** Minecraft's accounts come without the dashes, luma's offline ones with. */
	private static @Nullable UUID uuid(String id) {
		String hex = id.replace("-", "");
		if (!hex.matches("[0-9a-fA-F]{32}")) {
			return null;
		}
		return new UUID(Long.parseUnsignedLong(hex.substring(0, 16), 16), Long.parseUnsignedLong(hex.substring(16), 16));
	}

	/**
	 * The world of a survival server is often set to creative once someone has a
	 * copy of it. Minecraft counts no block broken in creative as mined, so many
	 * of them mean that the world was played in survival.
	 */
	private static boolean playedAsSurvival(WorldStats stats) {
		return stats.mined() >= SURVIVAL_MINED
			&& stats.mined() * TICKS_PER_HOUR >= stats.ticks() * SURVIVAL_MINED_PER_HOUR;
	}

	/** Adventure plays by the rules of survival, and counts there. */
	private static boolean isCreative(Path world) {
		for (String name : new String[] {"level.dat", "level.dat_old"}) {
			try {
				int mode = NbtIo.readCompressed(world.resolve(name), NbtAccounter.unlimitedHeap())
					.getCompoundOrEmpty("Data").getIntOr("GameType", 0);
				return mode == CREATIVE || mode == SPECTATOR;
			} catch (IOException | RuntimeException e) {
				LumaClient.LOGGER.warn("Could not read {} of {}", name, world, e);
			}
		}
		return false;
	}
}
