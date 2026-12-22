package cc.lumaapp.client.test;

import cc.lumaapp.client.hud.HudModule;
import cc.lumaapp.client.menu.ClientSettingsScreen;
import cc.lumaapp.client.menu.GameMenu;
import cc.lumaapp.client.menu.LumaTitleScreen;
import com.mojang.blaze3d.platform.InputConstants;
import net.fabricmc.fabric.api.client.gametest.v1.FabricClientGameTest;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;
import net.fabricmc.fabric.impl.client.gametest.threading.ThreadingImpl;
import net.minecraft.client.gui.screens.TitleScreen;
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
		String[] tabs = {"play", "wardrobe", "mods", "stats"};
		for (int i = 0; i < tabs.length; i++) {
			int index = i;
			context.runOnClient(client -> ((LumaTitleScreen) client.gui.screen()).showTab(index));
			context.waitTicks(30);
			picture(context, "menu-" + tabs[i]);
		}
		gameMenuAndBack(context);
		context.runOnClient(client -> client.gui.setScreen(new ClientSettingsScreen(client.gui.screen())));
		context.waitTicks(20);
		picture(context, "settings-menu");

		if (System.getProperty("luma.test.only", "all").equals("menu")) {
			context.setScreen(TitleScreen::new);
			context.waitTicks(5);
			return;
		}
		try (var world = context.worldBuilder().create()) {
			context.runOnClient(client -> {
				for (HudModule module : HudModule.values()) {
					module.placement().on = true;
				}
			});
			context.waitTicks(60);
			picture(context, "hud");
			context.runOnClient(client -> client.gui.setScreen(new ClientSettingsScreen(null)));
			context.waitTicks(20);
			picture(context, "settings-world");
			dragModule(context);
			context.runOnClient(client -> client.gui.setScreen(null));
			context.waitTicks(5);
		}
		context.setScreen(TitleScreen::new);
		context.waitTicks(40);
		picture(context, "menu-after-world");
		playFromMenu(context);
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
		context.waitTicks(5);
		context.runOnClient(client -> client.gui.screen().onClose());
		context.waitForScreen(GameMenu.class);
		context.clickScreenButton("luma_client.game_menu.back");
		context.waitForScreen(LumaTitleScreen.class);
	}

	private static void click(ClientGameTestContext context, float[] at) {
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

	/** Drags the FPS counter, which starts in the top left corner. */
	private static void dragModule(ClientGameTestContext context) {
		HudModule module = HudModule.values()[0];
		float before = module.placement().x;
		var input = context.getInput();
		input.setCursorPos(24, 16);
		context.waitTicks(2);
		input.holdMouse(InputConstants.MOUSE_BUTTON_LEFT);
		context.waitTicks(2);
		input.setCursorPos(224, 116);
		context.waitTicks(2);
		input.releaseMouse(InputConstants.MOUSE_BUTTON_LEFT);
		context.waitTicks(2);
		if (module.placement().x <= before) {
			throw new AssertionError("Dragging did not move " + module);
		}
	}

	private static void picture(ClientGameTestContext context, String name) {
		context.takeScreenshot(name);
	}
}
