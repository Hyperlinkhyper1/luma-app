package cc.lumaapp.client;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.data.LauncherInfo;
import cc.lumaapp.client.hud.HudOverlay;
import cc.lumaapp.client.hud.Zoom;
import cc.lumaapp.client.menu.ClientSettingsScreen;
import cc.lumaapp.client.menu.LumaTitleScreen;
import com.mojang.blaze3d.platform.InputConstants;
import net.fabricmc.api.ClientModInitializer;
import net.fabricmc.fabric.api.client.keymapping.v1.KeyMappingHelper;
import net.fabricmc.loader.api.FabricLoader;
import net.minecraft.client.KeyMapping;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.gui.screens.TitleScreen;
import net.minecraft.resources.Identifier;
import org.jspecify.annotations.Nullable;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

public final class LumaClient implements ClientModInitializer {
	public static final String ID = "luma_client";
	public static final Logger LOGGER = LoggerFactory.getLogger("Luma Client");
	public static final long STARTED_AT = System.currentTimeMillis();

	private static KeyMapping settingsKey;
	private static KeyMapping zoomKey;

	public static Identifier id(String path) {
		return Identifier.fromNamespaceAndPath(ID, path);
	}

	public static String version() {
		return FabricLoader.getInstance().getModContainer(ID)
			.map(mod -> mod.getMetadata().getVersion().getFriendlyString())
			.orElse("");
	}

	@Override
	public void onInitializeClient() {
		ClientConfig.load();
		LauncherInfo.load();
		KeyMapping.Category category = KeyMapping.Category.register(id("client"));
		settingsKey = KeyMappingHelper.registerKeyMapping(
			new KeyMapping("key.luma_client.settings", InputConstants.KEY_RSHIFT, category));
		zoomKey = KeyMappingHelper.registerKeyMapping(
			new KeyMapping("key.luma_client.zoom", InputConstants.KEY_C, category));
	}

	/** Runs once a frame while a world is on screen. */
	public static void inGameFrame(Minecraft minecraft) {
		while (settingsKey.consumeClick()) {
			if (minecraft.gui.screen() == null) {
				minecraft.gui.setScreen(new ClientSettingsScreen(null));
			}
		}
		Zoom.setHeld(ClientConfig.get().zoom && zoomKey.isDown() && minecraft.gui.screen() == null);
		HudOverlay.frame();
	}

	/** The title screen to show in place of {@code next}, or {@code next} itself. */
	public static @Nullable Screen replaceScreen(@Nullable Screen next) {
		if (next == null || next.getClass() != TitleScreen.class) {
			return next;
		}
		return usesOwnMenu() ? new LumaTitleScreen() : next;
	}

	public static boolean usesOwnMenu() {
		return ClientConfig.get().mainMenu && !Minecraft.getInstance().isDemo();
	}
}
