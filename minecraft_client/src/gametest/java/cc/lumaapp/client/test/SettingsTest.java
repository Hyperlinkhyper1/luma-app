package cc.lumaapp.client.test;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.menu.LumaTitleScreen;
import cc.lumaapp.client.menu.PacksScreen;
import cc.lumaapp.client.menu.SettingsPage;
import cc.lumaapp.client.menu.SettingsScreen;
import cc.lumaapp.client.scene.Season;
import cc.lumaapp.client.scene.Weather;
import cc.lumaapp.client.screenshot.ScreenshotSize;
import com.mojang.blaze3d.platform.InputConstants;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.function.Function;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;
import net.fabricmc.loader.api.FabricLoader;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.screens.PauseScreen;
import net.minecraft.client.gui.screens.options.OptionsScreen;

/** Uses luma's settings and resource packs with the mouse and the keyboard, as a player would. */
final class SettingsTest {
	private static final String FITS = "file/luma-test-fits";
	private static final String OLD = "file/luma-test-old";

	private SettingsTest() {
	}

	private static void check(boolean right, String otherwise) {
		if (!right) {
			throw new AssertionError(otherwise);
		}
	}

	private static float[] at(ClientGameTestContext context, String id) {
		return context.computeOnClient(client -> client.gui.screen() instanceof SettingsScreen settings
			? settings.middleOf(id)
			: client.gui.screen() instanceof PacksScreen packs ? packs.middleOf(id) : ((LumaTitleScreen) client.gui.screen()).middleOf(id));
	}

	private static void click(ClientGameTestContext context, String id) {
		float[] at = at(context, id);
		context.getInput().setCursorPos(at[0], at[1]);
		context.waitTicks(2);
		context.getInput().pressMouse(InputConstants.MOUSE_BUTTON_LEFT);
		context.waitTicks(3);
	}

	private static void drag(ClientGameTestContext context, float[] from, float x, float y, String picture) {
		var input = context.getInput();
		input.setCursorPos(from[0], from[1]);
		context.waitTicks(2);
		input.holdMouse(InputConstants.MOUSE_BUTTON_LEFT);
		context.waitTicks(2);
		input.setCursorPos((from[0] + x) / 2, (from[1] + y) / 2);
		context.waitTicks(3);
		input.setCursorPos(x, y);
		context.waitTicks(3);
		if (picture != null) {
			context.takeScreenshot(picture);
		}
		input.releaseMouse(InputConstants.MOUSE_BUTTON_LEFT);
		context.waitTicks(3);
	}

	private static <T> T of(ClientGameTestContext context, Function<Minecraft, T> read) {
		return context.computeOnClient(read::apply);
	}

	/** Starts at the main menu and ends there. */
	static void fromMenu(ClientGameTestContext context) {
		context.runOnClient(client -> ((LumaTitleScreen) client.gui.screen()).showTab(0));
		context.waitTicks(4);
		click(context, "options");
		context.waitForScreen(SettingsScreen.class);
		for (SettingsPage page : SettingsPage.values()) {
			context.runOnClient(client -> ((SettingsScreen) client.gui.screen()).show(page));
			context.waitTicks(8);
			context.takeScreenshot("settings-" + page.name().toLowerCase(java.util.Locale.ROOT));
		}
		for (String name : of(context, client -> ((SettingsScreen) client.gui.screen()).names())) {
			check(!name.matches("[a-zA-Z_]+(\\.[a-zA-Z_0-9]+)+"), "This setting has no name: " + name);
		}
		neighbours(context);
		slider(context);
		keys(context);
		village(context);
		screenshotSize(context);
		search(context);
		context.getInput().pressKey(InputConstants.KEY_ESCAPE);
		context.waitTicks(3);
		context.getInput().pressKey(InputConstants.KEY_ESCAPE);
		context.waitForScreen(LumaTitleScreen.class);
		packs(context);
	}

	/** With -Pmods=<sodium.jar>;<iris.jar> their screens have to open and lead back. */
	private static void neighbours(ClientGameTestContext context) {
		FabricLoader loader = FabricLoader.getInstance();
		if (loader.isModLoaded("sodium")) {
			context.runOnClient(client -> ((SettingsScreen) client.gui.screen()).show(SettingsPage.VIDEO));
			context.waitTicks(6);
			visit(context, "sodium");
		}
		if (loader.isModLoaded("iris")) {
			visit(context, "shaders");
		}
	}

	private static void visit(ClientGameTestContext context, String id) {
		click(context, id);
		context.waitFor(client -> !(client.gui.screen() instanceof SettingsScreen) && !(client.gui.screen() instanceof OptionsScreen));
		context.waitTicks(10);
		context.takeScreenshot("settings-" + id);
		context.runOnClient(client -> client.gui.screen().onClose());
		context.waitForScreen(SettingsScreen.class);
		context.waitTicks(4);
	}

	private static void slider(ClientGameTestContext context) {
		context.runOnClient(client -> ((SettingsScreen) client.gui.screen()).show(SettingsPage.VIDEO));
		context.waitTicks(6);
		int before = of(context, client -> client.options.fov().get());
		float[] at = at(context, "option options.fov");
		drag(context, at, at[0] + 60, at[1], null);
		int after = of(context, client -> client.options.fov().get());
		check(after != before, "Dragging the field of view did nothing: " + after);
		click(context, "reset option options.fov");
		check(of(context, client -> client.options.fov().get()) == 70, "The field of view did not go back to normal");
		boolean vsync = of(context, client -> client.options.enableVsync().get());
		click(context, "option options.vsync");
		check(of(context, client -> client.options.enableVsync().get()) != vsync, "The VSync switch did nothing");
		click(context, "option options.vsync");
	}

	/** The season and the weather behind the menu, found through the search. */
	private static void village(ClientGameTestContext context) {
		context.getInput().typeChars("in the menu");
		context.waitTicks(8);
		click(context, "season next");
		check(of(context, client -> ClientConfig.get().season) == Season.WINTER, "The season was not chosen");
		click(context, "season back");
		click(context, "season back");
		check(of(context, client -> ClientConfig.get().season) == Season.AUTUMN, "The seasons do not go round");
		click(context, "weather next");
		click(context, "weather next");
		check(of(context, client -> ClientConfig.get().weather) == Weather.RAIN, "The weather was not chosen");
		context.waitTicks(30);
		context.takeScreenshot("settings-weather");
		click(context, "reset season");
		click(context, "reset weather");
		check(of(context, client -> ClientConfig.get().season == null && ClientConfig.get().weather == Weather.SEASON),
			"The village did not go back to the season outside");
		context.getInput().pressKey(InputConstants.KEY_ESCAPE);
		context.waitTicks(3);
	}

	private static void screenshotSize(ClientGameTestContext context) {
		context.getInput().typeChars("screenshot size");
		context.waitTicks(8);
		for (int i = 0; i < 4; i++) {
			click(context, "screenshot size next");
		}
		check(of(context, client -> ClientConfig.get().screenshotSize) == ScreenshotSize.ULTRA_HD, "The screenshot size was not chosen");
		context.takeScreenshot("settings-screenshot-size");
		click(context, "reset screenshot size");
		check(of(context, client -> ClientConfig.get().screenshotSize) == ScreenshotSize.WINDOW, "The screenshot size did not go back");
		context.getInput().pressKey(InputConstants.KEY_ESCAPE);
		context.waitTicks(3);
	}

	/** F11 normally makes the window full screen, whatever is open. */
	private static void keys(ClientGameTestContext context) {
		context.runOnClient(client -> ((SettingsScreen) client.gui.screen()).show(SettingsPage.KEYS));
		context.waitTicks(6);
		String id = of(context, client -> "key " + firstKey(client).getName());
		boolean full = of(context, client -> client.options.fullscreen().get());
		click(context, id);
		context.takeScreenshot("settings-key-waiting");
		context.getInput().pressKey(InputConstants.KEY_F11);
		context.waitTicks(5);
		check(of(context, client -> firstKey(client).matches(InputConstants.getKey("key.keyboard.f11"))), "F11 was not bound");
		check(of(context, client -> client.options.fullscreen().get()) == full, "Binding F11 also changed the window");
		context.takeScreenshot("settings-key-shared");
		click(context, "reset " + id);
		check(of(context, client -> firstKey(client).isDefault()), "The key did not go back to its default");
	}

	private static net.minecraft.client.KeyMapping firstKey(Minecraft client) {
		return java.util.Arrays.stream(client.options.keyMappings).sorted().findFirst().orElseThrow();
	}

	private static void search(ClientGameTestContext context) {
		context.getInput().typeChars("chat");
		context.waitTicks(8);
		context.takeScreenshot("settings-search");
		at(context, "option options.chat.scale");
	}

	private static void write(Path folder, String description, String formats) throws IOException {
		Files.createDirectories(folder);
		Files.writeString(folder.resolve("pack.mcmeta"),
			"{\"pack\":{\"description\":\"" + description + "\"," + formats + "}}");
	}

	private static void packs(ClientGameTestContext context) {
		context.runOnClient(client -> {
			try {
				Path folder = client.getResourcePackDirectory();
				write(folder.resolve("luma-test-fits"), "\\u00a7aA pack that suits this version, with a description that is long enough to need a second line",
					"\"pack_format\":80,\"min_format\":80,\"max_format\":9999");
				write(folder.resolve("luma-test-old"), "Made long ago", "\"pack_format\":1");
			} catch (IOException e) {
				throw new java.io.UncheckedIOException(e);
			}
		});
		click(context, "packs");
		context.waitForScreen(PacksScreen.class);
		context.waitTicks(20);
		context.takeScreenshot("packs");
		List<String> before = chosen(context);
		check(!before.contains(FITS), "The test pack is already on");
		click(context, "add " + FITS);
		check(chosen(context).contains(FITS), "Add did not turn the pack on");
		click(context, "add " + OLD);
		context.takeScreenshot("packs-question");
		check(!chosen(context).contains(OLD), "A pack for another version went on without a question");
		click(context, "answer yes");
		check(chosen(context).contains(OLD), "The answer did not turn the pack on");

		int from = chosen(context).indexOf(FITS);
		float[] fits = at(context, "pack " + FITS);
		float[] old = at(context, "pack " + OLD);
		drag(context, fits, old[0], from < chosen(context).indexOf(OLD) ? old[1] + 40 : old[1] - 40, "packs-dragging");
		check(chosen(context).indexOf(FITS) != from, "Dragging did not change the order: " + chosen(context));
		context.takeScreenshot("packs-changed");
		click(context, "done");
		context.waitFor(client -> client.gui.screen() instanceof LumaTitleScreen && client.gui.overlay() == null, 600);
		check(of(context, client -> client.options.resourcePacks.contains(FITS)), "The pack was not applied");

		click(context, "packs");
		context.waitForScreen(PacksScreen.class);
		context.waitTicks(4);
		float[] left = at(context, "pack " + OLD);
		drag(context, left, 300, left[1], null);
		check(!chosen(context).contains(OLD), "Dragging a pack out of the list did not turn it off");
		click(context, "remove " + FITS);
		check(chosen(context).equals(before), "The packs are not as they were: " + chosen(context));
		click(context, "done");
		context.waitFor(client -> client.gui.screen() instanceof LumaTitleScreen && client.gui.overlay() == null, 600);
	}

	private static List<String> chosen(ClientGameTestContext context) {
		return context.computeOnClient(client -> ((PacksScreen) client.gui.screen()).chosen());
	}

	/** Starts and ends in the world, with no screen open. */
	static void fromPause(ClientGameTestContext context) {
		context.setScreen(() -> new PauseScreen(true));
		context.waitTicks(5);
		context.clickScreenButton("menu.options");
		context.waitForScreen(SettingsScreen.class);
		check(of(context, client -> client.gui.screen().isPauseScreen()), "The world goes on behind the settings");
		context.runOnClient(client -> ((SettingsScreen) client.gui.screen()).show(SettingsPage.LUMA));
		context.waitTicks(10);
		context.takeScreenshot("settings-pause");
		context.runOnClient(client -> ((SettingsScreen) client.gui.screen()).show(SettingsPage.MORE));
		context.waitTicks(4);
		at(context, "world");
		click(context, "vanilla");
		context.waitForScreen(OptionsScreen.class);
		context.runOnClient(client -> client.gui.screen().onClose());
		context.waitForScreen(SettingsScreen.class);
		context.runOnClient(client -> client.gui.screen().onClose());
		context.waitForScreen(PauseScreen.class);

		context.runOnClient(client -> ClientConfig.get().ownSettings = false);
		context.clickScreenButton("menu.options");
		context.waitForScreen(OptionsScreen.class);
		context.runOnClient(client -> {
			ClientConfig.get().ownSettings = true;
			client.gui.setScreen(null);
		});
		context.waitTicks(5);
	}
}
