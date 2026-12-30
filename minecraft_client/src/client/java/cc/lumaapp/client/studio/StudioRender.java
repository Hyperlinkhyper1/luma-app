package cc.lumaapp.client.studio;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.screenshot.SizedScreenshot;
import com.mojang.blaze3d.pipeline.RenderTarget;
import com.mojang.blaze3d.platform.NativeImage;
import com.mojang.blaze3d.platform.Window;
import com.mojang.blaze3d.systems.RenderSystem;
import java.io.BufferedOutputStream;
import java.io.IOException;
import java.io.OutputStream;
import java.lang.foreign.Arena;
import java.lang.foreign.MemorySegment;
import java.lang.foreign.ValueLayout;
import java.nio.channels.FileChannel;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardOpenOption;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.stream.IntStream;
import net.fabricmc.loader.api.FabricLoader;
import net.minecraft.client.Minecraft;
import net.minecraft.client.Screenshot;
import net.minecraft.util.Util;
import net.minecraft.world.phys.Vec3;
import org.joml.Matrix4f;
import org.jspecify.annotations.Nullable;

/**
 * Draws the view of the studio larger than the graphics card could at once. The whole view is drawn
 * several times, each time shifted by a part of a pixel, and the pixels of those frames go in between
 * each other. Every frame shows everything, so unlike with tiles a shader pack leaves no seams.
 *
 * <p>The game draws those frames itself, with a window that seems to have another size. The picture is
 * taken before the GUI is drawn over it.
 */
public final class StudioRender {
	private static final int SHADER_WARM_UP = 60;
	/** Shader packs smooth over the frames before, which has to be forgotten after a shift. */
	private static final int SHADER_SETTLE = 24;
	private static final int WARM_UP = 10;
	private static final int SETTLE = 1;
	private static final long LOADING = 1500;
	private static final long LOADING_TERRAIN = 6000;
	private static final long LONGEST_LOADING = 30_000;
	private static final int MOST_READING = 2;
	private static final int PREVIEW_WIDTH = 2560;
	private static final int TRIES = 6;
	private static final DateTimeFormatter NAME = DateTimeFormatter.ofPattern("uuuu-MM-dd_HH.mm.ss");

	public enum Stage {
		LOADING, DRAWING, SAVING, DONE, FAILED
	}

	private static @Nullable StudioRender current;

	private final Minecraft minecraft = Minecraft.getInstance();
	private final RenderSize size;
	private final int grid;
	private final int width;
	private final int height;
	private final boolean shaders;
	private final long startedAt = Util.getMillis();
	private final AtomicInteger reading = new AtomicInteger();
	private final Arena arena = Arena.ofShared();
	private final Path raw;
	private final Path file;
	private final MemorySegment pixels;
	private final ExecutorService thread = Executors.newSingleThreadExecutor(
		work -> Thread.ofPlatform().daemon().name("Luma studio").unstarted(work));
	private int windowWidth;
	private int windowHeight;
	private final int guiScale;
	private boolean sized;
	private int tries;
	private int pass;
	private int wait;
	private int woven;
	private volatile double saved;
	private volatile Stage stage = Stage.LOADING;
	private volatile boolean cancelled;

	private StudioRender(RenderSize size, int grid, boolean shaders) throws IOException {
		this.size = size;
		this.grid = grid;
		this.shaders = shaders;
		width = size.width / grid;
		height = size.height / grid;
		wait = shaders ? SHADER_WARM_UP : WARM_UP;
		Window window = minecraft.getWindow();
		windowWidth = window.getWidth();
		windowHeight = window.getHeight();
		guiScale = window.getGuiScale();
		Path folder = FabricLoader.getInstance().getGameDir().resolve("screenshots");
		Files.createDirectories(folder);
		String name = LocalDateTime.now().format(NAME) + "_" + size.label;
		Path free = folder.resolve(name + ".png");
		for (int i = 1; Files.exists(free); i++) {
			free = folder.resolve(name + "_" + i + ".png");
		}
		file = free;
		clean(folder);
		raw = folder.resolve(free.getFileName() + ".part");
		long bytes = 3L * size.width * size.height;
		if (Files.getFileStore(folder).getUsableSpace() < bytes * 2 + (256L << 20)) {
			throw new IOException("Not enough room on the disk");
		}
		try (FileChannel channel = FileChannel.open(raw, StandardOpenOption.CREATE, StandardOpenOption.TRUNCATE_EXISTING,
			StandardOpenOption.READ, StandardOpenOption.WRITE)) {
			pixels = channel.map(FileChannel.MapMode.READ_WRITE, 0, bytes, arena);
		}
	}

	/** Starts drawing what the player sees now. False when that is not possible. */
	public static boolean start(RenderSize size) {
		if (running() || !Studio.isOpen()) {
			return false;
		}
		boolean shaders = !ShaderChoice.current().isEmpty();
		int grid = size.grid(shaders, RenderSystem.getDevice().getDeviceInfo().limits().maxTextureSize());
		return start(size, grid, shaders);
	}

	/** With the number of frames given, for the client's own checks. */
	public static boolean start(RenderSize size, int grid, boolean shaders) {
		try {
			current = new StudioRender(size, grid, shaders);
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.error("Could not start a render", e);
			return false;
		}
		Minecraft minecraft = Minecraft.getInstance();
		if (minecraft.player != null) {
			minecraft.player.setDeltaMovement(Vec3.ZERO);
		}
		return true;
	}

	public static @Nullable StudioRender current() {
		return current;
	}

	/** Whether frames are being drawn, so nothing in the picture may move. */
	public static boolean running() {
		StudioRender now = current;
		return now != null && now.drawing();
	}

	private boolean drawing() {
		return stage == Stage.LOADING || stage == Stage.DRAWING;
	}

	public Stage stage() {
		return stage;
	}

	public Path file() {
		return file;
	}

	public RenderSize size() {
		return size;
	}

	/** From 0 to 1, over all stages. */
	public double progress() {
		return switch (stage) {
			case LOADING -> 0;
			case DRAWING -> 0.85 * (pass + 1 - wait / (double) Math.max(1, settle())) / (grid * grid);
			case SAVING -> 0.85 + 0.15 * saved;
			default -> 1;
		};
	}

	/** The part of the frame that is in the window, in pixels: the bottom left corner. */
	public int[] visible() {
		return sized ? new int[] {Math.min(windowWidth, width), Math.min(windowHeight, height)} : new int[] {windowWidth, windowHeight};
	}

	/** Real window pixels as a share of what the window seems to have, for a canvas that keeps its size. */
	public float zoom() {
		float real = Math.max(0.62F, Math.min(windowWidth / 1920F, windowHeight / 1080F));
		float seems = Math.max(0.62F, Math.min(width / 1920F, height / 1080F));
		return sized ? real / seems : 1;
	}

	private int settle() {
		return shaders ? SHADER_SETTLE : SETTLE;
	}

	/** Runs before each frame. */
	public static void beforeFrame() {
		StudioRender now = current;
		if (now == null || !now.drawing()) {
			return;
		}
		Window window = now.minecraft.getWindow();
		if (!now.sized || window.getWidth() != now.width || window.getHeight() != now.height) {
			if (now.sized) {
				// The player resized the real window meanwhile.
				now.windowWidth = window.getWidth();
				now.windowHeight = window.getHeight();
			}
			now.sized = true;
			SizedScreenshot.resize(now.minecraft, now.width, now.height, now.guiScale);
		}
	}

	/** Shifts the view for this frame, by less than one of its pixels. */
	public static void shift(Matrix4f projection) {
		StudioRender now = current;
		if (now == null || !now.drawing() || now.grid == 1) {
			return;
		}
		float right = (now.pass % now.grid + 0.5F) / now.grid - 0.5F;
		float down = (now.pass / now.grid + 0.5F) / now.grid - 0.5F;
		projection.set(new Matrix4f().translation(-2 * right / now.width, 2 * down / now.height, 0).mul(projection));
	}

	/** The world was drawn, and the GUI not yet. */
	public static void worldDrawn() {
		StudioRender now = current;
		if (now != null && now.drawing()) {
			try {
				now.next();
			} catch (RuntimeException e) {
				now.fail(e);
			}
		}
	}

	private void next() {
		RenderTarget target = minecraft.gameRenderer.mainRenderTarget();
		if (target.width != width || target.height != height) {
			if (++tries > TRIES) {
				throw new IllegalStateException("Not enough video memory for " + width + " × " + height);
			}
			return;
		}
		if (stage == Stage.LOADING) {
			long since = Util.getMillis() - startedAt;
			boolean loaded = since > (DistantTerrain.installed() ? LOADING_TERRAIN : LOADING)
				&& (minecraft.levelRenderer.hasRenderedAllSections() || since > LONGEST_LOADING);
			if (--wait > 0 || !loaded) {
				return;
			}
			stage = Stage.DRAWING;
			wait = settle();
			return;
		}
		if (--wait > 0 || reading.get() >= MOST_READING) {
			return;
		}
		int taken = pass;
		reading.incrementAndGet();
		Screenshot.takeScreenshot(target, image -> weave(image, taken));
		wait = settle();
		if (++pass == grid * grid) {
			pass--;
			stage = Stage.SAVING;
			restore();
		}
	}

	private void weave(NativeImage image, int taken) {
		if (cancelled) {
			image.close();
			return;
		}
		thread.execute(() -> {
			try (image) {
				if (cancelled) {
					return;
				}
				int across = taken % grid;
				int down = taken / grid;
				long stride = 3L * size.width;
				IntStream.range(0, height).parallel().forEach(y -> {
					long row = ((long) y * grid + down) * stride;
					for (int x = 0; x < width; x++) {
						int color = image.getPixel(x, y);
						long at = row + 3L * (x * grid + across);
						pixels.set(ValueLayout.JAVA_BYTE, at, (byte) (color >> 16));
						pixels.set(ValueLayout.JAVA_BYTE, at + 1, (byte) (color >> 8));
						pixels.set(ValueLayout.JAVA_BYTE, at + 2, (byte) color);
					}
				});
				woven++;
			} catch (RuntimeException e) {
				minecraft.execute(() -> fail(e));
				return;
			} finally {
				reading.decrementAndGet();
			}
			if (woven == grid * grid) {
				save();
			}
		});
	}

	private void save() {
		Path unfinished = raw.resolveSibling(file.getFileName() + ".tmp");
		Stage end = Stage.FAILED;
		try {
			try (OutputStream out = new BufferedOutputStream(Files.newOutputStream(unfinished), 1 << 20)) {
				PngWriter.write(out, pixels, size.width, size.height, done -> saved = done);
			}
			preview();
			Files.move(unfinished, file);
			end = Stage.DONE;
			LumaClient.LOGGER.info("Rendered {} in {} frames of {} x {}", file, grid * grid, width, height);
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.error("Could not save the render", e);
			unfinished.toFile().delete();
		} finally {
			letGo();
			stage = end;
		}
	}

	/** A small copy for the list of screenshots, because reading 16K back takes half a gigabyte. */
	private void preview() throws IOException {
		if (size.width <= PREVIEW_WIDTH) {
			return;
		}
		int step = size.width / PREVIEW_WIDTH;
		int wide = size.width / step;
		int high = size.height / step;
		try (NativeImage small = new NativeImage(wide, high, false)) {
			IntStream.range(0, high).parallel().forEach(y -> {
				for (int x = 0; x < wide; x++) {
					int red = 0;
					int green = 0;
					int blue = 0;
					for (int i = 0; i < step * step; i++) {
						long at = 3L * (((long) y * step + i / step) * size.width + (long) x * step + i % step);
						red += pixels.get(ValueLayout.JAVA_BYTE, at) & 255;
						green += pixels.get(ValueLayout.JAVA_BYTE, at + 1) & 255;
						blue += pixels.get(ValueLayout.JAVA_BYTE, at + 2) & 255;
					}
					int count = step * step;
					small.setPixel(x, y, 0xFF000000 | red / count << 16 | green / count << 8 | blue / count);
				}
			});
			Files.createDirectories(Capture.previews());
			small.writeToFile(Capture.previews().resolve(String.valueOf(file.getFileName())));
		}
	}

	/** A game that was closed during a render leaves hundreds of megabytes behind. */
	private static void clean(Path folder) throws IOException {
		try (var left = Files.newDirectoryStream(folder, "*K.png.{part,tmp}")) {
			left.forEach(file -> file.toFile().delete());
		}
	}

	private void restore() {
		if (sized) {
			sized = false;
			SizedScreenshot.resize(minecraft, windowWidth, windowHeight, guiScale);
		}
	}

	/** Gives the memory back; the last thing the thread does. */
	private void letGo() {
		arena.close();
		raw.toFile().delete();
		thread.shutdown();
	}

	private void fail(Throwable why) {
		if (cancelled || stage == Stage.FAILED) {
			return;
		}
		LumaClient.LOGGER.error("Could not render {} x {}", size.width, size.height, why);
		stop(Stage.FAILED);
	}

	private void stop(Stage end) {
		cancelled = true;
		stage = end;
		restore();
		thread.execute(this::letGo);
	}

	/** Stops drawing. A picture that is being saved is finished. */
	public static void cancel() {
		StudioRender now = current;
		if (now != null && now.drawing()) {
			now.stop(Stage.FAILED);
		}
		if (now != null && now.stage != Stage.SAVING) {
			current = null;
		}
	}
}
