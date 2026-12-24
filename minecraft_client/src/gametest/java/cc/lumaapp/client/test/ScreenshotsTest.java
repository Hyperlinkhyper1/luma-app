package cc.lumaapp.client.test;

import cc.lumaapp.client.menu.LumaTitleScreen;
import cc.lumaapp.client.menu.ScreenshotsScreen;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;
import net.fabricmc.loader.api.FabricLoader;

/** Opens the screenshots from the menu, looks at one, deletes it and leaves. */
final class ScreenshotsTest {
	static void fromMenu(ClientGameTestContext context) {
		context.runOnClient(client -> ((LumaTitleScreen) client.gui.screen()).showTab(0));
		context.waitTicks(4);
		Path folder = FabricLoader.getInstance().getGameDir().resolve("screenshots");
		Path first = context.takeScreenshot("screenshots-source");
		Path older = folder.resolve("2026-01-01_10.00.00.png");
		Path newer = folder.resolve("2026-01-02_10.00.00.png");
		try {
			Files.createDirectories(folder);
			Files.copy(first, older);
			Files.copy(first, newer);
			older.toFile().setLastModified(1_767_261_600_000L);
			newer.toFile().setLastModified(1_767_348_000_000L);
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
		click(context, "screenshots");
		context.waitForScreen(ScreenshotsScreen.class);
		context.waitTicks(30);
		context.takeScreenshot("screenshots");
		check(names(context).indexOf(name(newer)) < names(context).indexOf(name(older)), "The newest picture is not first");
		click(context, "shot " + name(newer));
		context.waitTicks(30);
		context.takeScreenshot("screenshots-one");
		click(context, "delete picture");
		context.takeScreenshot("screenshots-delete");
		click(context, "answer yes");
		check(!Files.exists(newer), "The picture was not deleted");
		check(Files.exists(older), "The wrong picture was deleted");
		click(context, "close picture");
		check(!names(context).contains(name(newer)), "The deleted picture is still listed");
		click(context, "done");
		context.waitForScreen(LumaTitleScreen.class);
		older.toFile().delete();
	}

	private static String name(Path file) {
		return String.valueOf(file.getFileName());
	}

	private static List<String> names(ClientGameTestContext context) {
		return context.computeOnClient(client -> ((ScreenshotsScreen) client.gui.screen()).names());
	}

	private static void click(ClientGameTestContext context, String id) {
		float[] at = context.computeOnClient(client -> client.gui.screen() instanceof ScreenshotsScreen shots
			? shots.middleOf(id) : ((LumaTitleScreen) client.gui.screen()).middleOf(id));
		LumaClientGameTest.click(context, at);
		context.waitTicks(3);
	}

	private static void check(boolean holds, String message) {
		if (!holds) {
			throw new AssertionError(message);
		}
	}
}
