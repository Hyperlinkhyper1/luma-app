package cc.lumaapp.client.menu;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.data.PlayTarget;
import cc.lumaapp.client.data.ServerTarget;
import cc.lumaapp.client.data.WorldTarget;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.concurrent.CompletableFuture;
import net.minecraft.client.Minecraft;
import net.minecraft.client.multiplayer.ServerData;
import net.minecraft.client.multiplayer.ServerList;
import net.minecraft.client.multiplayer.ServerStatusPinger;
import net.minecraft.world.level.storage.LevelStorageException;
import net.minecraft.world.level.storage.LevelSummary;
import org.jspecify.annotations.Nullable;

/** The worlds and servers the Play card offers, last played first. */
final class PlayTargets {
	static final int SHOWN = 5;

	private final ServerStatusPinger pinger = new ServerStatusPinger();
	private final List<PlayTarget> worlds = new ArrayList<>();
	private final List<PlayTarget> servers = new ArrayList<>();
	private @Nullable CompletableFuture<List<LevelSummary>> reading;
	private int worldCount;
	private int serverCount;

	void load() {
		close();
		Minecraft minecraft = Minecraft.getInstance();
		try {
			reading = minecraft.getLevelSource().loadLevelSummaries(minecraft.getLevelSource().findLevelCandidates());
		} catch (LevelStorageException e) {
			LumaClient.LOGGER.warn("Could not list the worlds", e);
			reading = null;
		}
		ServerList list = new ServerList(minecraft);
		list.load();
		serverCount = list.size();
		List<ServerData> found = new ArrayList<>();
		for (int i = 0; i < list.size(); i++) {
			found.add(list.get(i));
		}
		var joined = ClientConfig.get().serversJoined;
		found.sort(Comparator.comparingLong((ServerData server) -> joined.getOrDefault(server.ip, 0L)).reversed());
		found.stream().limit(SHOWN).map(ServerTarget::new).forEach(servers::add);
	}

	void tick(boolean showingServers) {
		if (reading != null && reading.isDone()) {
			try {
				List<LevelSummary> found = new ArrayList<>(reading.join());
				found.sort(Comparator.comparingLong(LevelSummary::getLastPlayed).reversed());
				worldCount = found.size();
				found.stream().limit(SHOWN).map(WorldTarget::new).forEach(worlds::add);
			} catch (RuntimeException e) {
				LumaClient.LOGGER.warn("Could not read the worlds", e);
			}
			reading = null;
		}
		if (showingServers) {
			servers.forEach(server -> ((ServerTarget) server).ping(pinger));
		}
		pinger.tick();
	}

	boolean loading(boolean multiplayer) {
		return !multiplayer && reading != null;
	}

	List<PlayTarget> shown(boolean multiplayer) {
		return multiplayer ? servers : worlds;
	}

	int count(boolean multiplayer) {
		return multiplayer ? serverCount : worldCount;
	}

	void close() {
		pinger.removeAll();
		worlds.forEach(PlayTarget::close);
		servers.forEach(PlayTarget::close);
		worlds.clear();
		servers.clear();
		reading = null;
	}
}
