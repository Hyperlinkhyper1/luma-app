package cc.lumaapp.client;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.data.LauncherInfo;
import cc.lumaapp.client.data.ServerStats;
import cc.lumaapp.client.hud.HudOverlay;
import cc.lumaapp.client.hud.Zoom;
import cc.lumaapp.client.media.NowPlaying;
import cc.lumaapp.client.menu.ClientSettingsScreen;
import cc.lumaapp.client.menu.EmoteWheel;
import cc.lumaapp.client.menu.LumaTitleScreen;
import cc.lumaapp.client.menu.SettingsPage;
import cc.lumaapp.client.menu.SettingsScreen;
import cc.lumaapp.client.menu.StudioScreen;
import cc.lumaapp.client.scene.SceneRenderer;
import cc.lumaapp.client.studio.Capturer;
import cc.lumaapp.client.studio.Studio;
import cc.lumaapp.client.wardrobe.Emotes;
import cc.lumaapp.client.wardrobe.OtherPlayers;
import cc.lumaapp.client.wardrobe.SharedEmotes;
import cc.lumaapp.client.wardrobe.Wardrobe;
import com.mojang.blaze3d.platform.InputConstants;
import net.fabricmc.api.ClientModInitializer;
import net.fabricmc.fabric.api.client.keymapping.v1.KeyMappingHelper;
import net.fabricmc.loader.api.FabricLoader;
import net.minecraft.client.KeyMapping;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.screens.PauseScreen;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.gui.screens.TitleScreen;
import net.minecraft.client.gui.screens.options.OptionsScreen;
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
	private static KeyMapping emotesKey;
	private static KeyMapping captureKey;
	private static KeyMapping songToggleKey;
	private static KeyMapping songNextKey;
	private static KeyMapping songPreviousKey;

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
		emotesKey = KeyMappingHelper.registerKeyMapping(
			new KeyMapping("key.luma_client.emotes", InputConstants.KEY_B, category));
		captureKey = KeyMappingHelper.registerKeyMapping(
			new KeyMapping("key.luma_client.capture", InputConstants.KEY_F9, category));
		songToggleKey = unbound("song_toggle", category);
		songNextKey = unbound("song_next", category);
		songPreviousKey = unbound("song_previous", category);
	}

	/** A key that does nothing until the player picks one. */
	private static KeyMapping unbound(String name, KeyMapping.Category category) {
		return KeyMappingHelper.registerKeyMapping(
			new KeyMapping("key.luma_client." + name, InputConstants.UNKNOWN.getValue(), category));
	}

	/** What the player presses to capture the world. */
	public static String captureKeyName() {
		return captureKey.getTranslatedKeyMessage().getString();
	}

	/** Runs once a frame while a world is on screen. */
	public static void inGameFrame(Minecraft minecraft) {
		while (settingsKey.consumeClick()) {
			if (minecraft.gui.screen() == null) {
				minecraft.gui.setScreen(new ClientSettingsScreen(null));
			}
		}
		while (emotesKey.consumeClick()) {
			if (minecraft.gui.screen() == null) {
				minecraft.gui.setScreen(new EmoteWheel(emotesKey));
			}
		}
		while (captureKey.consumeClick()) {
			if (!Studio.isOpen()) {
				Capturer.start(minecraft);
			}
		}
		Capturer.frame(minecraft);
		Studio.frame(minecraft);
		while (songToggleKey.consumeClick()) {
			NowPlaying.toggle();
		}
		while (songNextKey.consumeClick()) {
			NowPlaying.next();
		}
		while (songPreviousKey.consumeClick()) {
			NowPlaying.previous();
		}
		Wardrobe.poll();
		OtherPlayers.frame(minecraft);
		Emotes.frame(minecraft);
		SharedEmotes.frame(minecraft);
		ServerStats.frame(minecraft);
		Zoom.setHeld(ClientConfig.get().zoom && zoomKey.isDown() && minecraft.gui.screen() == null);
		HudOverlay.frame();
		SceneRenderer.INSTANCE.release();
	}

	/** The screen of luma's to show in place of {@code next}, or {@code next} itself. */
	public static @Nullable Screen replaceScreen(@Nullable Screen next) {
		Screen now = Minecraft.getInstance().gui.screen();
		if (next instanceof PauseScreen && Studio.isOpen()) {
			return new StudioScreen();
		}
		if (next != null && next.getClass() == OptionsScreen.class && now instanceof PauseScreen && ClientConfig.get().ownSettings) {
			return new SettingsScreen(now, SettingsPage.VIDEO);
		}
		if (next == null || next.getClass() != TitleScreen.class) {
			return next;
		}
		return usesOwnMenu() ? new LumaTitleScreen() : next;
	}

	public static boolean usesOwnMenu() {
		return ClientConfig.get().mainMenu && !Minecraft.getInstance().isDemo();
	}
}
