package cc.lumaapp.client.menu;

import cc.lumaapp.client.LumaClient;
import com.mojang.blaze3d.platform.NativeImage;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import net.fabricmc.loader.api.FabricLoader;
import net.fabricmc.loader.api.ModContainer;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.renderer.texture.ExternalTextureProvider;
import net.minecraft.client.renderer.texture.TextureResources;
import net.minecraft.resources.Identifier;
import org.jspecify.annotations.Nullable;

/** The mods of this instance, without the ones that came inside another mod. */
final class ModList {
	private static final int LARGEST_ICON = 2 << 20;

	static final class Entry {
		final String name;
		final String version;
		final String description;
		private final ModContainer mod;
		private @Nullable TextureResources texture;
		private @Nullable Identifier icon;
		private boolean tried;

		private Entry(ModContainer mod) {
			this.mod = mod;
			this.name = mod.getMetadata().getName();
			this.version = mod.getMetadata().getVersion().getFriendlyString();
			this.description = mod.getMetadata().getDescription().replaceAll("\\s+", " ").strip();
		}

		@Nullable Identifier icon() {
			if (!tried) {
				tried = true;
				mod.getMetadata().getIconPath(64).flatMap(mod::findPath).ifPresent(this::load);
			}
			return icon;
		}

		private void load(Path path) {
			try {
				if (Files.size(path) > LARGEST_ICON) {
					return;
				}
				try (InputStream in = Files.newInputStream(path); NativeImage full = NativeImage.read(in)) {
					NativeImage small = new NativeImage(96, 96, false);
					full.resizeSubRectTo(0, 0, full.getWidth(), full.getHeight(), small);
					texture = TextureResources.from2dImage(() -> "luma mod icon", small);
					small.close();
				}
				icon = LumaClient.id("mod_icon/" + mod.getMetadata().getId());
				Minecraft.getInstance().getTextureManager().registerProvider(icon, new ExternalTextureProvider(texture));
			} catch (java.io.IOException | RuntimeException e) {
				LumaClient.LOGGER.debug("Could not read the icon of {}", name, e);
			}
		}
	}

	final List<Entry> entries;

	ModList() {
		entries = new ArrayList<>(FabricLoader.getInstance().getAllMods().stream()
			.filter(mod -> mod.getContainingMod().isEmpty())
			.filter(mod -> !mod.getMetadata().getType().equals("builtin"))
			.map(Entry::new)
			.sorted(Comparator.comparing(entry -> entry.name.toLowerCase(java.util.Locale.ROOT)))
			.toList());
	}

	/** Mod Menu's own screen, for the settings of other mods, when it is installed. */
	static @Nullable Screen modMenu(Screen parent) {
		if (!hasModMenu()) {
			return null;
		}
		try {
			return (Screen) Class.forName("com.terraformersmc.modmenu.api.ModMenuApi")
				.getMethod("createModsScreen", Screen.class).invoke(null, parent);
		} catch (ReflectiveOperationException | ClassCastException e) {
			LumaClient.LOGGER.warn("Could not open Mod Menu", e);
			return null;
		}
	}

	static boolean hasModMenu() {
		return FabricLoader.getInstance().isModLoaded("modmenu");
	}

	void close() {
		for (Entry entry : entries) {
			if (entry.texture != null) {
				Minecraft.getInstance().getTextureManager().release(entry.icon);
				entry.texture.close();
				entry.texture = null;
				entry.icon = null;
				entry.tried = false;
			}
		}
	}
}
