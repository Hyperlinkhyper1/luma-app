package cc.lumaapp.client.studio;

import cc.lumaapp.client.LumaClient;
import java.io.File;
import java.io.IOException;
import java.lang.reflect.Field;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.PreparedStatement;
import java.sql.SQLException;
import java.util.ArrayList;
import java.util.List;
import net.fabricmc.loader.api.FabricLoader;
import net.minecraft.client.multiplayer.ClientLevel;
import net.minecraft.world.level.Level;
import org.jspecify.annotations.Nullable;

/**
 * Copies the terrain that Voxy or Distant Horizons remembers beyond the render distance. Both keep
 * it in a database that is open while the game runs, so the copy is made by that database itself.
 */
final class DistantTerrain {
	private static final long ROOM_TO_SPARE = 1L << 30;

	/** One copy to make, away from the game's own thread. */
	interface Copy {
		void make() throws Exception;
	}

	private DistantTerrain() {
	}

	static boolean installed() {
		FabricLoader loader = FabricLoader.getInstance();
		return loader.isModLoaded("voxy") || loader.isModLoaded("distanthorizons");
	}

	/**
	 * Finds what there is to copy. Runs on the game's thread, and what it returns has to be made or dropped:
	 * until then Voxy keeps the world open.
	 */
	static List<Copy> of(ClientLevel level, Path world, Path dimensionFolder) throws Exception {
		List<Copy> copies = new ArrayList<>();
		if (FabricLoader.getInstance().isModLoaded("voxy")) {
			Copy voxy = voxy(level, world.resolve("voxy"));
			if (voxy != null) {
				copies.add(voxy);
			}
		}
		if (FabricLoader.getInstance().isModLoaded("distanthorizons")) {
			Copy horizons = distantHorizons(level, dimensionFolder.resolve("data"));
			if (horizons != null) {
				copies.add(horizons);
			}
		}
		return copies;
	}

	/**
	 * RocksDB makes a checkpoint: its files never change, so those are linked rather than copied. That takes
	 * hardly any time or room, however much was explored.
	 */
	private static @Nullable Copy voxy(ClientLevel level, Path target) throws ReflectiveOperationException {
		Class<?> identifiers = Class.forName("me.cortex.voxy.commonImpl.WorldIdentifier");
		Object identifier = identifiers.getMethod("of", Level.class).invoke(null, level);
		Object engine = identifier == null ? null : identifiers.getMethod("getNullable").invoke(identifier);
		if (engine == null) {
			return null;
		}
		String id = (String) identifiers.getMethod("getWorldId").invoke(identifier);
		Object database = database(engine.getClass().getField("storage").get(engine), 0);
		if (database == null) {
			throw new IllegalStateException("Voxy does not keep this world in RocksDB");
		}
		Object instance = Class.forName("me.cortex.voxy.commonImpl.VoxyCommon").getMethod("getInstance").invoke(null);
		Path base = (Path) instance.getClass().getMethod("getStorageBasePath").invoke(instance);
		var hold = engine.getClass().getMethod("acquireRef");
		var letGo = engine.getClass().getMethod("releaseRef");
		hold.invoke(engine);
		return () -> {
			try {
				Path storage = target.resolve(id).resolve("storage");
				Files.createDirectories(storage.getParent());
				Class<?> checkpoints = Class.forName("org.rocksdb.Checkpoint");
				Object checkpoint = checkpoints.getMethod("create", Class.forName("org.rocksdb.RocksDB")).invoke(null, database);
				try (AutoCloseable closing = (AutoCloseable) checkpoint) {
					checkpoints.getMethod("createCheckpoint", String.class).invoke(checkpoint, storage.toString());
				}
				Path config = base.resolve("config.json");
				if (Files.exists(config)) {
					Files.copy(config, target.resolve("config.json"), StandardCopyOption.REPLACE_EXISTING);
				}
			} finally {
				letGo.invoke(engine);
			}
		};
	}

	/** The database under the layers Voxy wraps around it for packing and compressing. */
	private static @Nullable Object database(@Nullable Object storage, int depth) throws ReflectiveOperationException {
		if (storage == null || depth > 6) {
			return null;
		}
		for (Class<?> type = storage.getClass(); type != null && type != Object.class; type = type.getSuperclass()) {
			for (Field field : type.getDeclaredFields()) {
				String kind = field.getType().getName();
				if (field.getType().isPrimitive() || !kind.startsWith("org.rocksdb.RocksDB") && !kind.startsWith("me.cortex.voxy.common.config.")) {
					continue;
				}
				field.setAccessible(true);
				Object value = field.get(storage);
				Object found = kind.equals("org.rocksdb.RocksDB") ? value : database(value, depth + 1);
				if (found != null) {
					return found;
				}
			}
		}
		return null;
	}

	private static @Nullable Copy distantHorizons(ClientLevel level, Path target) throws ReflectiveOperationException {
		Object worlds = Class.forName("com.seibel.distanthorizons.api.DhApi$Delayed").getField("worldProxy").get(null);
		Class<?> proxy = Class.forName("com.seibel.distanthorizons.api.interfaces.world.IDhApiWorldProxy");
		if (worlds == null || !(boolean) proxy.getMethod("worldLoaded").invoke(worlds)) {
			return null;
		}
		Class<?> wrapper = Class.forName("com.seibel.distanthorizons.api.interfaces.world.IDhApiLevelWrapper");
		String dimension = level.dimension().identifier().toString();
		for (Object each : (Iterable<?>) proxy.getMethod("getAllLoadedLevelWrappers").invoke(worlds)) {
			File folder = (File) wrapper.getMethod("getDhSaveFolder").invoke(each);
			String name = String.valueOf(wrapper.getMethod("getDimensionName").invoke(each));
			if (folder == null || !name.equals(dimension) && !dimension.endsWith(":" + name)) {
				continue;
			}
			Path database = folder.toPath().resolve("DistantHorizons.sqlite");
			if (Files.exists(database)) {
				return () -> copyDatabase(database, target.resolve("DistantHorizons.sqlite"));
			}
		}
		return null;
	}

	private static void copyDatabase(Path from, Path to) throws IOException, SQLException, ClassNotFoundException {
		Files.createDirectories(to.getParent());
		if (Files.getFileStore(to.getParent()).getUsableSpace() < Files.size(from) + ROOM_TO_SPARE) {
			throw new IOException("Not enough room for a copy of " + from);
		}
		Class.forName("dh_sqlite.JDBC");
		try (Connection connection = DriverManager.getConnection("jdbc:dh_sqlite:" + from);
			PreparedStatement copy = connection.prepareStatement("VACUUM INTO ?")) {
			copy.setString(1, to.toString());
			copy.execute();
		}
	}

	/** Keeps Distant Horizons from making up terrain around a capture. */
	static void onlyRead() {
		if (!FabricLoader.getInstance().isModLoaded("distanthorizons")) {
			return;
		}
		try {
			Object worlds = Class.forName("com.seibel.distanthorizons.api.DhApi$Delayed").getField("worldProxy").get(null);
			Class.forName("com.seibel.distanthorizons.api.interfaces.world.IDhApiWorldProxy")
				.getMethod("setReadOnly", boolean.class).invoke(worlds, true);
		} catch (ReflectiveOperationException | RuntimeException | LinkageError e) {
			LumaClient.LOGGER.warn("Distant Horizons may add to the terrain of this capture", e);
		}
	}
}
