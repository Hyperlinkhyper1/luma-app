package cc.lumaapp.client.menu;

import cc.lumaapp.client.LumaClient;
import net.fabricmc.loader.api.FabricLoader;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.screens.Screen;
import org.jspecify.annotations.Nullable;

/** The settings screens of mods that replace or extend the game's, when they are installed. */
public final class Neighbours {
	private Neighbours() {
	}

	static boolean hasSodium() {
		return FabricLoader.getInstance().isModLoaded("sodium");
	}

	static boolean hasIris() {
		return FabricLoader.getInstance().isModLoaded("iris");
	}

	public static boolean hasEssential() {
		FabricLoader loader = FabricLoader.getInstance();
		return loader.isModLoaded("essential") || loader.isModLoaded("essential-container");
	}

	static @Nullable Screen sodium(Screen parent) {
		try {
			return (Screen) Class.forName("net.caffeinemc.mods.sodium.client.gui.VideoSettingsScreen")
				.getMethod("createScreen", Screen.class).invoke(null, parent);
		} catch (ReflectiveOperationException | ClassCastException | LinkageError e) {
			LumaClient.LOGGER.warn("Could not open Sodium's settings", e);
			return null;
		}
	}

	static @Nullable Screen shaders(Screen parent) {
		try {
			Class<?> api = Class.forName("net.irisshaders.iris.api.v0.IrisApi");
			return (Screen) api.getMethod("openMainIrisScreenObj", Object.class).invoke(api.getMethod("getInstance").invoke(null), parent);
		} catch (ReflectiveOperationException | ClassCastException | LinkageError e) {
			LumaClient.LOGGER.warn("Could not open the shader packs", e);
			return null;
		}
	}

	static boolean openEssentialSettings() {
		try {
			Class<?> configClass = Class.forName("gg.essential.config.McEssentialConfig");
			Object config = configClass.getField("INSTANCE").get(null);
			Screen settings = (Screen) configClass.getMethod("gui").invoke(config);
			if (settings == null) {
				return false;
			}
			try {
				Class<?> guiUtilClass = Class.forName("gg.essential.util.GuiUtil");
				Object guiUtil = guiUtilClass.getField("INSTANCE").get(null);
				guiUtilClass.getMethod("openScreen", Screen.class).invoke(guiUtil, settings);
			} catch (ReflectiveOperationException | LinkageError e) {
				Minecraft.getInstance().gui.setScreen(settings);
			}
			return true;
		} catch (ReflectiveOperationException | ClassCastException | LinkageError e) {
			LumaClient.LOGGER.warn("Could not open Essential's settings", e);
			return false;
		}
	}
}
