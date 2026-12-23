package cc.lumaapp.client.menu;

import cc.lumaapp.client.LumaClient;
import net.fabricmc.loader.api.FabricLoader;
import net.minecraft.client.gui.screens.Screen;
import org.jspecify.annotations.Nullable;

/** The settings screens of the graphics mods that replace the game's, when they are installed. */
final class Neighbours {
	private Neighbours() {
	}

	static boolean hasSodium() {
		return FabricLoader.getInstance().isModLoaded("sodium");
	}

	static boolean hasIris() {
		return FabricLoader.getInstance().isModLoaded("iris");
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
}
