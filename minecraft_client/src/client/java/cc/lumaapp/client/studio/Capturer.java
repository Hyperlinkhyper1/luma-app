package cc.lumaapp.client.studio;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.mc.Game;
import cc.lumaapp.client.mc.WorldFormat;
import com.mojang.blaze3d.platform.NativeImage;
import it.unimi.dsi.fastutil.longs.LongOpenHashSet;
import it.unimi.dsi.fastutil.longs.LongSet;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.Deque;
import java.util.List;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicInteger;
import net.minecraft.SharedConstants;
import net.minecraft.client.Minecraft;
import net.minecraft.client.Screenshot;
import net.minecraft.client.multiplayer.ClientLevel;
import net.minecraft.client.multiplayer.ServerData;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.core.registries.Registries;
import net.minecraft.util.Util;
import net.minecraft.world.level.chunk.LevelChunk;
import net.minecraft.world.level.chunk.status.ChunkStatus;
import net.minecraft.world.level.chunk.storage.SerializableChunkData;
import org.jspecify.annotations.Nullable;

/**
 * Saves the world as the player's game knows it now: the chunks around them, who and what is in it,
 * the time, the weather and the distant terrain. The chunks are read a few milliseconds a frame.
 */
public final class Capturer {
	private static final long PER_FRAME = 4_000_000;
	private static final int MOST_WAITING = 96;
	private static final int PICTURE_WIDTH = 960;
	private static final long SHOW_RESULT = 5000;
	private static final DateTimeFormatter NAME = DateTimeFormatter.ofPattern("uuuu-MM-dd_HH.mm.ss");

	private static @Nullable Capturer current;
	private static @Nullable Capture wantsPicture;
	private static String message = "";
	private static long messageUntil;

	private final Capture capture = new Capture();
	private final ClientLevel level;
	private final Path folder;
	private final CaptureWriter writer;
	private final Deque<LevelChunk> left = new ArrayDeque<>();
	private final LongSet saved = new LongOpenHashSet();
	private final AtomicInteger waiting = new AtomicInteger();
	private final ExecutorService thread = Executors.newSingleThreadExecutor(
		work -> Thread.ofPlatform().daemon().name("Luma capture").priority(Thread.MIN_PRIORITY).unstarted(work));
	private final int total;
	private List<DistantTerrain.Copy> terrain = List.of();
	private volatile @Nullable Throwable trouble;
	private boolean read;

	private Capturer(Minecraft minecraft, ClientLevel level) throws IOException {
		this.level = level;
		String name = LocalDateTime.now().format(NAME);
		Path place = Capture.root().resolve(name);
		for (int i = 1; Files.exists(place); i++) {
			place = Capture.root().resolve(name + "_" + i);
		}
		folder = place;
		Files.createDirectories(folder);
		capture.in(folder);
		describe(minecraft);
		List<LevelChunk> chunks = chunks(minecraft);
		total = chunks.size();
		left.addAll(chunks);
		writer = new CaptureWriter(folder, level);
		writer.entities(level);
		try {
			terrain = DistantTerrain.of(level, folder, writer.dimensionFolder());
			capture.lods = terrain.isEmpty() ? DistantTerrain.installed() ? Capture.Lods.FAILED : Capture.Lods.NONE : Capture.Lods.SAVED;
		} catch (Exception | LinkageError e) {
			LumaClient.LOGGER.warn("Could not reach the distant terrain", e);
			capture.lods = Capture.Lods.FAILED;
		}
		wantsPicture = capture;
		thread.execute(this::copyTerrain);
	}

	private void describe(Minecraft minecraft) {
		ServerData server = minecraft.getCurrentServer();
		var local = minecraft.getSingleplayerServer();
		capture.place = local != null ? local.getWorldData().getLevelName() : server != null ? server.name : "Minecraft";
		capture.takenAt = System.currentTimeMillis();
		capture.minecraft = SharedConstants.getCurrentVersion().name();
		capture.dataVersion = SharedConstants.getCurrentVersion().dataVersion().version();
		capture.dimension = level.dimension().identifier().toString();
		level.dimensionTypeRegistration().unwrapKey().ifPresent(key -> capture.dimensionType = key.identifier().toString());
		capture.biomeSeed = Game.biomeSeed(level);
		var camera = minecraft.gameRenderer.mainCamera();
		var player = minecraft.player;
		capture.x = camera.position().x;
		capture.y = camera.position().y - (player == null ? 0 : player.getEyeHeight());
		capture.z = camera.position().z;
		capture.yaw = camera.yRot();
		capture.pitch = camera.xRot();
		capture.fov = minecraft.options.fov().get();
		capture.rain = level.getRainLevel(1);
		capture.thunder = level.getThunderLevel(1);
		level.registryAccess().lookup(Registries.WORLD_CLOCK).ifPresent(clocks -> clocks.listElements().forEach(
			clock -> capture.clocks.put(clock.key().identifier().toString(), WorldFormat.time(level, clock))));
	}

	private List<LevelChunk> chunks(Minecraft minecraft) {
		List<LevelChunk> found = new ArrayList<>();
		var center = minecraft.gameRenderer.mainCamera().blockPosition();
		int middleX = center.getX() >> 4;
		int middleZ = center.getZ() >> 4;
		int radius = minecraft.options.getEffectiveRenderDistance() + 4;
		for (int x = middleX - radius; x <= middleX + radius; x++) {
			for (int z = middleZ - radius; z <= middleZ + radius; z++) {
				LevelChunk chunk = level.getChunkSource().getChunk(x, z, ChunkStatus.FULL, false);
				if (chunk != null) {
					found.add(chunk);
				}
			}
		}
		found.sort(Comparator.comparingInt(chunk -> {
			int x = chunk.getPos().x() - middleX;
			int z = chunk.getPos().z() - middleZ;
			return x * x + z * z;
		}));
		return found;
	}

	/** Runs once the world of a frame is drawn and nothing of the HUD is, for the picture in the list. */
	public static void worldDrawn() {
		Capture capture = wantsPicture;
		if (capture == null) {
			return;
		}
		wantsPicture = null;
		Minecraft minecraft = Minecraft.getInstance();
		Screenshot.takeScreenshot(minecraft.gameRenderer.mainRenderTarget(), image -> Util.ioPool().execute(() -> {
			try (image) {
				int width = Math.min(PICTURE_WIDTH, image.getWidth());
				try (NativeImage small = new NativeImage(width, Math.max(1, image.getHeight() * width / image.getWidth()), false)) {
					image.resizeSubRectTo(0, 0, image.getWidth(), image.getHeight(), small);
					small.writeToFile(capture.picture());
				}
			} catch (IOException e) {
				LumaClient.LOGGER.warn("Could not save the picture of a capture", e);
			}
		}));
	}

	/** Starts a capture of the world on screen, unless one is being made. */
	public static void start(Minecraft minecraft) {
		if (current != null || minecraft.level == null || minecraft.player == null) {
			return;
		}
		try {
			current = new Capturer(minecraft, minecraft.level);
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.error("Could not capture the world", e);
			say("studio.capture.failed");
		}
	}

	/** Runs once a frame while a world is on screen. */
	public static void frame(Minecraft minecraft) {
		Capturer now = current;
		if (now == null || now.read) {
			return;
		}
		if (minecraft.level != now.level) {
			stop();
			return;
		}
		if (now.trouble == null) {
			now.readSome();
		}
		if (now.left.isEmpty() || now.trouble != null) {
			now.read = true;
			now.thread.execute(now::finish);
			now.thread.shutdown();
		}
	}

	/** The player left before every chunk was read. */
	public static void stop() {
		Capturer now = current;
		if (now != null && !now.read) {
			now.read = true;
			now.trouble = new IllegalStateException("The world was left before it was saved");
			now.left.clear();
			now.thread.execute(now::finish);
			now.thread.shutdown();
		}
	}

	private void readSome() {
		long until = System.nanoTime() + PER_FRAME;
		while (!left.isEmpty() && waiting.get() < MOST_WAITING && System.nanoTime() < until) {
			LevelChunk chunk = left.poll();
			SerializableChunkData data = CaptureWriter.copy(level, chunk);
			saved.add(chunk.getPos().pack());
			waiting.incrementAndGet();
			thread.execute(() -> {
				try {
					if (trouble == null) {
						writer.chunk(data);
					}
				} catch (Exception e) {
					trouble = e;
				} finally {
					waiting.decrementAndGet();
				}
			});
		}
	}

	private void copyTerrain() {
		for (DistantTerrain.Copy copy : terrain) {
			try {
				copy.make();
			} catch (Exception | LinkageError e) {
				LumaClient.LOGGER.warn("Could not copy the distant terrain", e);
				capture.lods = Capture.Lods.FAILED;
			}
		}
	}

	private void finish() {
		Throwable wrong = trouble;
		try (writer) {
			if (wrong == null) {
				writer.finish();
			}
		} catch (Exception e) {
			wrong = e;
		}
		try {
			if (wrong == null) {
				capture.save(saved);
			}
		} catch (IOException e) {
			wrong = e;
		}
		if (wrong != null) {
			LumaClient.LOGGER.error("Could not capture the world", wrong);
			try {
				Capture.delete(folder);
			} catch (IOException e) {
				LumaClient.LOGGER.warn("Could not delete the unfinished capture in {}", folder, e);
			}
		} else {
			LumaClient.LOGGER.info("Captured {} chunks in {}, distant terrain {}", saved.size(), folder, capture.lods);
		}
		String result = wrong != null ? "studio.capture.failed"
			: capture.lods == Capture.Lods.FAILED ? "studio.capture.no_lods" : "studio.capture.done";
		Minecraft.getInstance().execute(() -> {
			current = null;
			say(result);
		});
	}

	private static void say(String key) {
		message = I18n.get("luma_client." + key);
		messageUntil = Util.getMillis() + SHOW_RESULT;
	}

	public static boolean busy() {
		return current != null;
	}

	/** The folder that is being filled now. */
	static @Nullable Path folderInUse() {
		Capturer now = current;
		return now == null ? null : now.folder;
	}

	/** Deletes what earlier games left unfinished, away from the game's thread. */
	public static CompletableFuture<Void> cleanUp() {
		Path busy = folderInUse();
		return CompletableFuture.runAsync(() -> Capture.cleanUp(busy), Util.ioPool());
	}

	/** What to tell the player about the capture, or null. */
	public static @Nullable String status() {
		Capturer now = current;
		if (now != null) {
			int done = now.total - now.left.size() - now.waiting.get();
			return I18n.get("luma_client.studio.capture.busy", now.total == 0 ? 100 : Math.max(0, done) * 100 / now.total);
		}
		return Util.getMillis() < messageUntil ? message : null;
	}
}
