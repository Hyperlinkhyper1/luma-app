package cc.lumaapp.client.menu;

import net.fabricmc.loader.api.FabricLoader;
import net.minecraft.client.gui.components.Button;
import net.minecraft.client.gui.screens.TitleScreen;
import net.minecraft.network.chat.Component;

/**
 * Minecraft's own title screen with a way back to luma's. Other mods put their
 * buttons there, and Essential its whole sidebar, so it stays within reach.
 */
public final class GameMenu extends TitleScreen {
	static boolean hasEssential() {
		FabricLoader loader = FabricLoader.getInstance();
		return loader.isModLoaded("essential") || loader.isModLoaded("essential-container");
	}

	@Override
	protected void init() {
		super.init();
		addRenderableWidget(Button.builder(
			Component.translatable("luma_client.game_menu.back"), button -> minecraft.gui.setScreen(new LumaTitleScreen())
		).bounds(6, 6, 90, 20).build());
	}
}
