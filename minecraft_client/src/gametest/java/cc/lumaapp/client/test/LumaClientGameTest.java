package cc.lumaapp.client.test;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.hud.HudModule;
import cc.lumaapp.client.hud.HudOverlay;
import cc.lumaapp.client.media.SongTest;
import cc.lumaapp.client.packs.DownloadPacksTest;
import cc.lumaapp.client.menu.ClientSettingsScreen;
import cc.lumaapp.client.menu.GameMenu;
import cc.lumaapp.client.menu.LumaTitleScreen;
import cc.lumaapp.client.scene.Look;
import cc.lumaapp.client.scene.SceneRenderer;
import cc.lumaapp.client.scene.Season;
import cc.lumaapp.client.screenshot.ScreenshotSize;
import cc.lumaapp.client.wardrobe.WardrobeTest;
import cc.lumaapp.client.scene.Weather;
import com.mojang.blaze3d.platform.InputConstants;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.function.Consumer;
import net.fabricmc.fabric.api.client.gametest.v1.FabricClientGameTest;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;
import net.fabricmc.fabric.impl.client.gametest.threading.ThreadingImpl;
import net.minecraft.client.gui.screens.PauseScreen;
import net.minecraft.client.gui.screens.TitleScreen;
import net.minecraft.client.gui.screens.worldselection.CreateWorldScreen;
import net.minecraft.client.gui.screens.worldselection.SelectWorldScreen;
import net.minecraft.network.chat.Component;

/** Opens every screen of the client in a real game and takes a picture of each. */
public final class LumaClientGameTest implements FabricClientGameTest {
	@Override
	public void runTest(ClientGameTestContext context) {
		context.waitTicks(60);
		context.runOnClient(client -> {
			if (!(client.gui.screen() instanceof LumaTitleScreen)) {
				throw new AssertionError("The game opened " + client.gui.screen() + " instead of luma's menu");
			}
		});
		String only = System.getProperty("luma.test.only", "all");
		if (only.equals("settings")) {
			SettingsTest.fromMenu(context);
			return;
		}
		if (only.equals("packs")) {
			DownloadPacksTest.fromMenu(context);
			return;
		}
		if (only.equals("modrinth")) {
			DownloadPacksTest.live(context);
			return;
		}
		if (only.equals("menus")) {
			MenusTest.fromMenu(context);
			return;
		}
		if (only.equals("stats")) {
			StatsTest.fromMenu(context);
			StatsTest.onServer(context);
			return;
		}
		if (only.equals("screenshots")) {
			ScreenshotsTest.fromMenu(context);
			ScreenshotSizeTest.take(context, ScreenshotSize.ULTRA_HD, "size-menu");
			try (var world = context.worldBuilder().create()) {
				ScreenshotSizeTest.inWorld(context);
			}
			return;
		}
		if (only.equals("studio")) {
			StudioTest.run(context);
			return;
		}
		if (only.equals("editor")) {
			try (var world = context.worldBuilder().create()) {
				overlay(context, command -> world.getServer().runCommand(command));
				context.runOnClient(client -> client.gui.setScreen(null));
				context.waitTicks(5);
			}
			return;
		}
		if (only.equals("song")) {
			SongTest.fromMenu(context);
			try (var world = context.worldBuilder().create()) {
				SongTest.inWorld(context);
			}
			return;
		}
		if (only.equals("clothes")) {
			WardrobeTest.fromMenu(context);
			return;
		}
		if (only.equals("shop")) {
			ShopTest.fromMenu(context);
			return;
		}
		if (only.equals("entities")) {
			entities(context);
			return;
		}
		if (only.equals("wardrobe")) {
			wardrobe(context);
			return;
		}
		seasons(context);
		if (only.equals("seasons")) {
			return;
		}
		String[] tabs = {"play", "wardrobe", "mods", "stats"};
		for (int i = 0; i < tabs.length; i++) {
			int index = i;
			context.runOnClient(client -> ((LumaTitleScreen) client.gui.screen()).showTab(index));
			context.waitTicks(30);
			picture(context, "menu-" + tabs[i]);
		}
		context.runOnClient(client -> ((LumaTitleScreen) client.gui.screen()).showTab(0));
		ShopTest.fromMenu(context);
		StatsTest.fromMenu(context);
		ScreenshotsTest.fromMenu(context);
		context.setScreen(TitleScreen::new);
		context.waitTicks(5);
		tipOverPanel(context);
		gameMenuAndBack(context);
		context.runOnClient(client -> client.gui.setScreen(new ClientSettingsScreen(client.gui.screen())));
		context.waitTicks(20);
		picture(context, "settings-menu");

		context.setScreen(TitleScreen::new);
		context.waitTicks(5);
		SettingsTest.fromMenu(context);
		DownloadPacksTest.fromMenu(context);
		MenusTest.fromMenu(context);
		if (only.equals("menu")) {
			return;
		}
		try (var world = context.worldBuilder().create()) {
			overlay(context, command -> world.getServer().runCommand(command));
			context.runOnClient(client -> client.gui.setScreen(null));
			SongTest.inWorld(context);
			ScreenshotSizeTest.inWorld(context);
			context.setScreen(() -> new PauseScreen(true));
			context.waitTicks(20);
			picture(context, "pause");
			context.runOnClient(client -> client.gui.setScreen(null));
			SettingsTest.fromPause(context);
			context.runOnClient(client -> client.gui.setScreen(null));
			context.waitTicks(5);
		}
		worldScreens(context);
		context.setScreen(TitleScreen::new);
		context.waitTicks(40);
		picture(context, "menu-after-world");
		playFromMenu(context);
		StatsTest.onServer(context);
		entities(context);
		wardrobe(context);
	}

	private static void entities(ClientGameTestContext context) {
		try (var world = context.worldBuilder().create()) {
			context.waitTicks(40);
			EntitiesTest.inWorld(context, world);
		}
	}

	private static void wardrobe(ClientGameTestContext context) {
		WardrobeTest.fromMenu(context);
		try (var world = context.worldBuilder().create()) {
			context.waitTicks(40);
			WardrobeTest.inWorld(context, world);
		}
		WardrobeTest.afterWorld(context);
	}

	/** The village follows the date, here and south of the equator, and is built again for each season. */
	private static void seasons(ClientGameTestContext context) {
		Season[] year = {
			Season.WINTER, Season.WINTER, Season.SPRING, Season.SPRING, Season.SPRING, Season.SUMMER,
			Season.SUMMER, Season.SUMMER, Season.AUTUMN, Season.AUTUMN, Season.AUTUMN, Season.WINTER
		};
		for (int month = 1; month <= 12; month++) {
			LocalDate first = LocalDate.of(2027, month, 1);
			for (LocalDate day : new LocalDate[] {first, first.plusMonths(1).minusDays(1)}) {
				expect(year[month - 1], Season.at(day, ZoneId.of("Europe/Amsterdam")), day);
				expect(year[(month + 5) % 12], Season.at(day, ZoneId.of("Australia/Sydney")), day);
				expect(year[(month + 5) % 12], Season.at(day, ZoneId.of("America/Sao_Paulo")), day);
			}
		}
		for (Season season : Season.values()) {
			show(context, season, Weather.SEASON);
		}
		show(context, Season.WINTER, Weather.CLEAR);
		show(context, Season.SUMMER, Weather.RAIN);
		show(context, Season.AUTUMN, Weather.STORM);
		show(context, Season.SPRING, Weather.SNOW);
		show(context, Season.WINTER, Weather.FOG);
		context.runOnClient(client -> {
			ClientConfig.get().season = null;
			ClientConfig.get().weather = Weather.SEASON;
		});
		context.waitTicks(20);
		context.runOnClient(client -> expect(Season.outside(), SceneRenderer.INSTANCE.shown().season(), LocalDate.now()));
	}

	/** Takes what the player can choose in the settings, and waits until the village has been built for it. */
	private static void show(ClientGameTestContext context, Season season, Weather weather) {
		context.runOnClient(client -> {
			ClientConfig.get().season = season;
			ClientConfig.get().weather = weather;
		});
		context.waitFor(client -> new Look(season, weather).equals(SceneRenderer.INSTANCE.shown()), 200);
		context.waitTicks(20);
		picture(context, ("season-" + season + "-" + weather).toLowerCase(java.util.Locale.ROOT));
	}

	private static void expect(Season wanted, Season got, LocalDate day) {
		if (wanted != got) {
			throw new AssertionError(day + " is " + got + " instead of " + wanted);
		}
	}

	/** Points at a button whose tip reaches over the card above it. */
	private static void tipOverPanel(ClientGameTestContext context) {
		context.runOnClient(client -> ((LumaTitleScreen) client.gui.screen()).showTab(0));
		context.waitTicks(4);
		float[] at = context.computeOnClient(client -> ((LumaTitleScreen) client.gui.screen()).middleOf("screenshots"));
		context.getInput().setCursorPos(at[0], at[1]);
		context.waitTicks(20);
		picture(context, "menu-tip");
	}

	/** Minecraft's own menu opens from luma's, survives a visit to the options, and leads back. */
	private static void gameMenuAndBack(ClientGameTestContext context) {
		context.runOnClient(client -> ((LumaTitleScreen) client.gui.screen()).showTab(0));
		context.waitTicks(4);
		click(context, context.computeOnClient(client -> ((LumaTitleScreen) client.gui.screen()).middleOf("game menu")));
		context.waitForScreen(GameMenu.class);
		context.waitTicks(20);
		picture(context, "game-menu");
		context.clickScreenButton("menu.options");
		context.waitTicks(20);
		picture(context, "options");
		widgets(context);
		context.runOnClient(client -> client.gui.screen().onClose());
		context.waitForScreen(GameMenu.class);
		context.clickScreenButton("luma_client.game_menu.back");
		context.waitForScreen(LumaTitleScreen.class);
	}

	/** The game's own screens, whose buttons, switches and sliders are drawn by Skin. */
	private static void widgets(ClientGameTestContext context) {
		for (String page : new String[] {"skinCustomisation", "sounds", "video", "controls", "language", "accessibility"}) {
			context.clickScreenButton("options." + page);
			context.waitTicks(20);
			picture(context, "options-" + page);
			context.runOnClient(client -> client.gui.screen().onClose());
			context.waitTicks(5);
		}
	}

	private static void worldScreens(ClientGameTestContext context) {
		context.setScreen(() -> new SelectWorldScreen(new TitleScreen()));
		context.waitTicks(40);
		picture(context, "worlds");
		context.runOnClient(client -> CreateWorldScreen.openFresh(client, () -> {
		}));
		context.waitForScreen(CreateWorldScreen.class);
		context.waitTicks(20);
		picture(context, "create-world");
	}

	static void click(ClientGameTestContext context, float[] at) {
		context.getInput().setCursorPos(at[0], at[1]);
		context.waitTicks(2);
		context.getInput().pressMouse(InputConstants.MOUSE_BUTTON_LEFT);
	}

	/** Presses Play with the mouse, which has to open the world made before. */
	private static void playFromMenu(ClientGameTestContext context) {
		click(context, context.computeOnClient(client -> ((LumaTitleScreen) client.gui.screen()).middleOf("play")));
		context.waitFor(client -> client.level != null && client.player != null && client.gui.screen() == null, 600);
		context.waitTicks(20);
		picture(context, "played-from-menu");
		// The framework puts off a disconnect asked for in a test, so the menu
		// the game would open after it has to be opened here.
		context.runOnClient(client -> client.level.disconnect(Component.empty()));
		context.waitFor(client -> !ThreadingImpl.isServerRunning && client.level == null, 1200);
		context.waitTicks(2);
		context.setScreen(TitleScreen::new);
		context.waitTicks(20);
	}

	/** Drags the coordinates, which start in the top left corner. */
	private static void dragModule(ClientGameTestContext context) {
		HudModule module = HudModule.COORDINATES;
		float before = module.placement().x;
		var input = context.getInput();
		input.setCursorPos(24, 16);
		context.waitTicks(2);
		input.holdMouse(InputConstants.MOUSE_BUTTON_LEFT);
		context.waitTicks(2);
		input.setCursorPos(224, 116);
		context.waitTicks(8);
		picture(context, "editor-drag");
		input.releaseMouse(InputConstants.MOUSE_BUTTON_LEFT);
		context.waitTicks(2);
		if (module.placement().x <= before) {
			throw new AssertionError("Dragging did not move " + module);
		}
	}

	/** Every part over the game, and then in the overlay editor. */
	private static void overlay(ClientGameTestContext context, Consumer<String> commands) {
		for (String piece : new String[] {
			"head with diamond_helmet", "chest with iron_chestplate[damage=170]", "legs with diamond_leggings", "feet with leather_boots[damage=58]"
		}) {
			commands.accept("item replace entity @a armor." + piece);
		}
		context.runOnClient(client -> {
			ClientConfig.get().hud.clear();
			for (HudModule module : HudModule.values()) {
				module.placement().on = true;
			}
		});
		context.waitTicks(60);
		picture(context, "hud");
		touching(context);
		context.runOnClient(client -> client.gui.setScreen(new ClientSettingsScreen(null)));
		context.waitTicks(20);
		picture(context, "settings-world");
		dragModule(context);
		editor(context);
	}

	/** Parts that start in the same corner stand next to each other, never on top of each other. */
	private static void touching(ClientGameTestContext context) {
		context.runOnClient(client -> {
			var places = HudOverlay.lastPlaces();
			for (var one : places.entrySet()) {
				for (var other : places.entrySet()) {
					float[] a = one.getValue();
					float[] b = other.getValue();
					if (one != other && one.getKey() != other.getKey() && a[0] < b[0] + b[2] - 0.01F && b[0] < a[0] + a[2] - 0.01F
						&& a[1] < b[1] + b[3] - 0.01F && b[1] < a[1] + a[3] - 0.01F) {
						throw new AssertionError(one.getKey() + " covers " + other.getKey());
					}
				}
			}
		});
	}

	/** The overlay editor's cards, taking a part away, and Cancel, which has to bring it back. */
	private static void editor(ClientGameTestContext context) {
		HudModule module = HudModule.COORDINATES;
		var input = context.getInput();
		for (String name : new String[] {"help", "parts"}) {
			click(context, middleOf(context, name));
			context.waitTicks(15);
			picture(context, "editor-" + name);
		}
		click(context, middleOf(context, "module " + module.id));
		context.waitTicks(2);
		if (module.placement().on) {
			throw new AssertionError("The card did not take " + module + " away");
		}
		click(context, middleOf(context, "cancel"));
		context.waitTicks(2);
		if (!module.placement().on || module.placement().x > 0.05F) {
			throw new AssertionError("Cancel did not put " + module + " back");
		}
		context.runOnClient(client -> client.gui.setScreen(new ClientSettingsScreen(null)));
		context.waitTicks(4);
		input.setCursorPos(24, 24);
		context.waitTicks(2);
		input.pressMouse(InputConstants.MOUSE_BUTTON_RIGHT);
		context.waitTicks(2);
		if (module.placement().on) {
			throw new AssertionError("A right click did not remove " + module);
		}
		click(context, middleOf(context, "all settings"));
		context.waitForScreen(cc.lumaapp.client.menu.SettingsScreen.class);
		context.runOnClient(client -> client.gui.screen().onClose());
		context.waitForScreen(ClientSettingsScreen.class);
		context.waitTicks(2);
		click(context, middleOf(context, "cancel"));
		context.waitTicks(2);
		if (!module.placement().on) {
			throw new AssertionError("Cancel did not bring " + module + " back");
		}
	}

	private static float[] middleOf(ClientGameTestContext context, String id) {
		return context.computeOnClient(client -> ((ClientSettingsScreen) client.gui.screen()).middleOf(id));
	}

	private static void picture(ClientGameTestContext context, String name) {
		context.takeScreenshot(name);
	}
}
