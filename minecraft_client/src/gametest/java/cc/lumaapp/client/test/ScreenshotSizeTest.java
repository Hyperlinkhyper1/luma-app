package cc.lumaapp.client.test;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.screenshot.ScreenshotSize;
import com.mojang.blaze3d.platform.InputConstants;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.ByteBuffer;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.stream.Stream;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;
import net.fabricmc.loader.api.FabricLoader;
import net.minecraft.client.gui.screens.inventory.InventoryScreen;

/** Presses the screenshot key at every size, and checks the file and that the window is as it was. */
final class ScreenshotSizeTest {
	private static final Path FOLDER = FabricLoader.getInstance().getGameDir().resolve("screenshots");

	private ScreenshotSizeTest() {
	}

	static void inWorld(ClientGameTestContext context) {
		context.waitTicks(40);
		for (ScreenshotSize size : ScreenshotSize.values()) {
			take(context, size, "size-" + size);
		}
		context.setScreen(() -> new InventoryScreen(net.minecraft.client.Minecraft.getInstance().player));
		context.waitTicks(5);
		take(context, ScreenshotSize.QUAD_HD, "size-inventory");
		context.runOnClient(client -> client.gui.setScreen(null));
		context.waitTicks(5);
		context.takeScreenshot("size-after");
	}

	static void take(ClientGameTestContext context, ScreenshotSize size, String name) {
		context.runOnClient(client -> ClientConfig.get().screenshotSize = size);
		List<Integer> before = window(context);
		ScreenshotSize.Pixels wanted = size.of(before.get(0), before.get(1));
		Set<Path> known = files();
		context.getInput().pressKey(InputConstants.KEY_F2);
		context.waitFor(client -> files().stream().anyMatch(file -> !known.contains(file) && complete(file)), 400);
		Set<Path> made = files();
		made.removeAll(known);
		if (made.size() != 1) {
			throw new AssertionError("One screenshot became " + made);
		}
		Path file = made.iterator().next();
		try {
			ByteBuffer head = ByteBuffer.wrap(Files.readAllBytes(file), 16, 8);
			int width = head.getInt();
			int height = head.getInt();
			if (width != wanted.width() || height != wanted.height()) {
				throw new AssertionError(size + " became " + width + " x " + height + " instead of " + wanted);
			}
			Files.move(file, FOLDER.resolveSibling(name.toLowerCase(java.util.Locale.ROOT) + ".png"), StandardCopyOption.REPLACE_EXISTING);
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
		context.waitTicks(3);
		if (!before.equals(window(context))) {
			throw new AssertionError("The window went from " + before + " to " + window(context));
		}
		context.runOnClient(client -> {
			var target = client.gameRenderer.mainRenderTarget();
			if (target.width != before.get(0) || target.height != before.get(1)) {
				throw new AssertionError("The game still draws at " + target.width + " x " + target.height);
			}
			ClientConfig.get().screenshotSize = ScreenshotSize.WINDOW;
		});
	}

	private static List<Integer> window(ClientGameTestContext context) {
		return context.computeOnClient(client -> List.of(client.getWindow().getWidth(), client.getWindow().getHeight(),
			client.getWindow().getGuiScale(), client.getWindow().getGuiScaledWidth(), client.getWindow().getGuiScaledHeight()));
	}

	/** A PNG ends with an empty IEND chunk, so a file without one is still being written. */
	private static boolean complete(Path file) {
		try {
			byte[] bytes = Files.readAllBytes(file);
			return bytes.length > 32 && new String(bytes, bytes.length - 8, 4, java.nio.charset.StandardCharsets.US_ASCII).equals("IEND");
		} catch (IOException e) {
			return false;
		}
	}

	private static Set<Path> files() {
		if (!Files.isDirectory(FOLDER)) {
			return new HashSet<>();
		}
		try (Stream<Path> all = Files.list(FOLDER)) {
			return new HashSet<>(all.filter(file -> file.getFileName().toString().matches("\\d{4}-.*\\.png")).toList());
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
	}
}
