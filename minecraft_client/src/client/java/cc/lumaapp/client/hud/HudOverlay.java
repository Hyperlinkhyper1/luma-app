package cc.lumaapp.client.hud;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.menu.ClientSettingsScreen;
import cc.lumaapp.client.studio.StudioHud;
import cc.lumaapp.client.ui.Canvas;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.multiplayer.ServerData;

/** Draws the modules that are on over the game. */
public final class HudOverlay {
	private static String lastServer = "";

	private HudOverlay() {
	}

	/** Remembers which servers were joined, for the main menu's Recent list. */
	public static void frame() {
		ServerData server = Minecraft.getInstance().getCurrentServer();
		String address = server == null || server.isLan() || server.isRealm() ? "" : server.ip;
		if (!address.equals(lastServer)) {
			lastServer = address;
			if (!address.isEmpty()) {
				ClientConfig.get().joined(address);
			}
		}
	}

	public static void draw(GuiGraphicsExtractor graphics) {
		StudioHud.draw(graphics);
		Minecraft minecraft = Minecraft.getInstance();
		if (minecraft.gui.hud.isHidden() || minecraft.getDebugOverlay().showDebugScreen()
			|| minecraft.gui.screen() instanceof ClientSettingsScreen) {
			return;
		}
		Canvas canvas = HudModule.canvas(graphics);
		for (HudModule module : HudModule.values()) {
			if (module.placement().on && module.hasContent()) {
				float[] at = place(canvas, module);
				module.draw(canvas, at[0], at[1], new float[] {at[2], at[3]});
			}
		}
	}

	/** Left, top, width and height of a module. */
	public static float[] place(Canvas canvas, HudModule module) {
		float[] size = module.size(canvas);
		ClientConfig.Placement placement = module.placement();
		return new float[] {
			Math.clamp(placement.x, 0, 1) * (canvas.width - size[0]),
			Math.clamp(placement.y, 0, 1) * (canvas.height - size[1]),
			size[0], size[1]
		};
	}
}
