package cc.lumaapp.client.studio;

import cc.lumaapp.client.LumaClient;
import com.google.gson.Gson;
import com.google.gson.GsonBuilder;
import com.google.gson.JsonParseException;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.ByteBuffer;
import java.nio.file.FileVisitResult;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.SimpleFileVisitor;
import java.nio.file.attribute.BasicFileAttributes;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;
import java.util.stream.Stream;
import it.unimi.dsi.fastutil.longs.LongOpenHashSet;
import it.unimi.dsi.fastutil.longs.LongSet;
import net.fabricmc.loader.api.FabricLoader;
import org.jspecify.annotations.Nullable;

/** A moment of a world, kept as a small world of its own in {@code luma-captures}. */
public final class Capture {
	public enum Lods {
		/** No mod that draws distant terrain. */
		NONE,
		SAVED,
		/** There was distant terrain, but it could not be copied. */
		FAILED
	}

	private static final Gson GSON = new GsonBuilder().setPrettyPrinting().create();
	private static final Pattern NAME = Pattern.compile("\\d{4}-\\d\\d-\\d\\d_\\d\\d\\.\\d\\d\\.\\d\\d(_\\d+)?");
	private static final String RECORD = "capture.json";
	private static final String CHUNKS = "chunks.bin";

	/** What the player was in: the name of the world or the address of the server. */
	public String place = "";
	public long takenAt;
	public String minecraft = "";
	public int dataVersion;
	public String dimension = "minecraft:overworld";
	public String dimensionType = "minecraft:overworld";
	/** Decides how biomes run into each other, and what Voxy calls the world. Newer versions keep it on the server. */
	public @Nullable Long biomeSeed;
	public double x;
	public double y;
	public double z;
	public float yaw;
	public float pitch;
	public float fov = 70;
	public float rain;
	public float thunder;
	/** World clock to its ticks: what time it was. */
	public Map<String, Long> clocks = new LinkedHashMap<>();
	public Lods lods = Lods.NONE;

	private transient Path folder = Path.of("");

	public static Path root() {
		return FabricLoader.getInstance().getGameDir().resolve("luma-captures");
	}

	/** Small versions of large renders, by the name of the picture. */
	public static Path previews() {
		return root().resolve("previews");
	}

	public Path folder() {
		return folder;
	}

	public String id() {
		return String.valueOf(folder.getFileName());
	}

	public Path picture() {
		return folder.resolve("picture.png");
	}

	void in(Path place) {
		folder = place;
	}

	/** Written last, so a folder without it is a capture that was cut off. */
	void save(LongSet chunks) throws IOException {
		ByteBuffer bytes = ByteBuffer.allocate(chunks.size() * Long.BYTES);
		chunks.forEach(bytes::putLong);
		Files.write(folder.resolve(CHUNKS), bytes.array());
		Files.writeString(folder.resolve(RECORD), GSON.toJson(this));
	}

	LongSet chunks() throws IOException {
		ByteBuffer bytes = ByteBuffer.wrap(Files.readAllBytes(folder.resolve(CHUNKS)));
		LongSet chunks = new LongOpenHashSet(bytes.remaining() / Long.BYTES);
		while (bytes.remaining() >= Long.BYTES) {
			chunks.add(bytes.getLong());
		}
		return chunks;
	}

	/** Every finished capture, the newest first. */
	public static List<Capture> all() {
		List<Capture> found = new ArrayList<>();
		for (Path each : folders()) {
			Path record = each.resolve(RECORD);
			if (!Files.isRegularFile(record)) {
				continue;
			}
			try {
				Capture read = GSON.fromJson(Files.readString(record), Capture.class);
				if (read != null && read.clocks != null && read.dimension != null && read.dimensionType != null) {
					read.folder = each;
					found.add(read);
				}
			} catch (IOException | JsonParseException e) {
				LumaClient.LOGGER.warn("Could not read the capture in {}", each, e);
			}
		}
		found.sort(Comparator.comparingLong((Capture capture) -> capture.takenAt).reversed());
		return found;
	}

	/** Deletes what is left of captures that were cut off, except the one being made. */
	static void cleanUp(@Nullable Path busy) {
		for (Path each : folders()) {
			if (!each.equals(busy) && !Files.exists(each.resolve(RECORD))) {
				try {
					delete(each);
				} catch (IOException e) {
					LumaClient.LOGGER.warn("Could not delete the unfinished capture in {}", each, e);
				}
			}
		}
	}

	private static List<Path> folders() {
		if (!Files.isDirectory(root())) {
			return List.of();
		}
		try (Stream<Path> all = Files.list(root())) {
			return all.filter(each -> NAME.matcher(String.valueOf(each.getFileName())).matches() && Files.isDirectory(each)).toList();
		} catch (IOException | UncheckedIOException e) {
			LumaClient.LOGGER.warn("Could not look for captures", e);
			return List.of();
		}
	}

	public void delete() throws IOException {
		// Without its record it is not a capture anymore, also when the rest can't be deleted yet.
		Files.deleteIfExists(folder.resolve(RECORD));
		delete(folder);
	}

	/** Deletes only what is in luma's own folder. Links are deleted themselves and never followed. */
	static void delete(Path folder) throws IOException {
		if (!folder.normalize().startsWith(root().normalize()) || folder.normalize().equals(root().normalize())) {
			throw new IOException(folder + " is not a capture");
		}
		Files.walkFileTree(folder, new SimpleFileVisitor<>() {
			@Override
			public FileVisitResult visitFile(Path file, BasicFileAttributes attributes) throws IOException {
				Files.delete(file);
				return FileVisitResult.CONTINUE;
			}

			@Override
			public FileVisitResult postVisitDirectory(Path each, @Nullable IOException trouble) throws IOException {
				if (trouble != null) {
					throw trouble;
				}
				Files.delete(each);
				return FileVisitResult.CONTINUE;
			}
		});
	}
}
