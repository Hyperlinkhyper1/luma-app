package cc.lumaapp.client.hud;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.menu.ClientSettingsScreen;
import cc.lumaapp.client.studio.StudioHud;
import cc.lumaapp.client.ui.Canvas;
import java.util.ArrayList;
import java.util.EnumMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.function.Predicate;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.multiplayer.ServerData;
import org.jspecify.annotations.Nullable;

/** Draws the modules that are on over the game. */
public final class HudOverlay {
	/** Between modules in a row. */
	private static final int BESIDE = 3;
	private static final int EFFECT_ROW = 26;
	private static Map<HudModule, float[]> lastPlaces = Map.of();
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
		SongPlayer.beginFrame();
		Minecraft minecraft = Minecraft.getInstance();
		if (minecraft.gui.hud.isHidden() || minecraft.getDebugOverlay().showDebugScreen()
			|| minecraft.gui.screen() instanceof ClientSettingsScreen) {
			return;
		}
		Canvas canvas = HudModule.canvas(graphics);
		lastPlaces = layout(canvas, HudModule::hasContent, null);
		lastPlaces.forEach((module, at) ->
			module.draw(canvas, at[0], at[1], new float[] {at[2], at[3]}));
	}

	/**
	 * Where every module goes that is on. The ones in the same corner, or the same middle of an edge, stand next to
	 * each other: in a row along the top and bottom, and below each other on the left. The one being dragged is on its own.
	 */
	public static Map<HudModule, float[]> layout(Canvas canvas, Predicate<HudModule> shown, @Nullable HudModule dragged) {
		Map<HudModule, float[]> places = new EnumMap<>(HudModule.class);
		Map<Integer, List<HudModule>> together = new LinkedHashMap<>();
		for (HudModule module : HudModule.values()) {
			ClientConfig.Placement placement = module.placement();
			if (!placement.on || !shown.test(module)) {
				continue;
			}
			places.put(module, place(canvas, module));
			int across = anchor(placement.x);
			int down = anchor(placement.y);
			if (module != dragged && across >= 0 && down >= 0) {
				together.computeIfAbsent(down * 3 + across, key -> new ArrayList<>()).add(module);
			}
		}
		together.forEach((anchor, modules) -> {
			int across = anchor % 3;
			int down = anchor / 3;
			if (across == 0 || down == 1) {
				column(canvas, modules, places, across / 2.0F, down / 2.0F);
			} else {
				row(canvas, modules, places, across / 2.0F, down / 2.0F);
			}
			if (across == 2 && down == 0) {
				float below = effects(canvas);
				modules.forEach(module -> places.get(module)[1] += below);
			}
		});
		return places;
	}

	/** What was drawn where, for the client's own checks. */
	public static Map<HudModule, float[]> lastPlaces() {
		return lastPlaces;
	}

	/** 0, 1 or 2 for the start, the middle or the end of the screen, or -1 for anywhere else. */
	private static int anchor(float share) {
		int nearest = Math.round(share * 2);
		return Math.abs(share * 2 - nearest) < 0.0005F ? nearest : -1;
	}

	private static void column(Canvas c, List<HudModule> modules, Map<HudModule, float[]> places, float across, float down) {
		float total = 0;
		for (int i = 0; i < modules.size(); i++) {
			total += places.get(modules.get(i))[3] + (i == 0 ? 0 : between(modules.get(i - 1), modules.get(i)));
		}
		float y = (c.height - total) * down;
		for (int i = 0; i < modules.size(); i++) {
			float[] at = places.get(modules.get(i));
			y += i == 0 ? 0 : between(modules.get(i - 1), modules.get(i));
			at[1] = c.snap(y);
			y += at[3];
		}
	}

	/** Lines of text form one block, like the lines of the coordinates. */
	private static float between(HudModule above, HudModule below) {
		return above.isLines() && below.isLines() ? 0 : Boxes.GAP;
	}

	private static void row(Canvas c, List<HudModule> modules, Map<HudModule, float[]> places, float across, float down) {
		float total = (modules.size() - 1) * BESIDE;
		for (HudModule module : modules) {
			total += places.get(module)[2];
		}
		float x = (c.width - total) * across;
		for (HudModule module : modules) {
			float[] at = places.get(module);
			at[0] = c.snap(x);
			x += at[2] + BESIDE;
		}
	}

	/** The room Minecraft needs in the top right corner for the icons of potion effects: one row of good, one of bad. */
	private static float effects(Canvas c) {
		var player = Minecraft.getInstance().player;
		if (player == null) {
			return 0;
		}
		int rows = 0;
		for (var effect : player.getActiveEffects()) {
			if (effect.showIcon()) {
				rows = Math.max(rows, effect.getEffect().value().isBeneficial() ? 1 : 2);
			}
		}
		return c.snap(rows * EFFECT_ROW / c.guiExact(1));
	}

	/** Left, top, width and height of a module that stands by itself. */
	public static float[] place(Canvas canvas, HudModule module) {
		float[] size = module.size(canvas);
		ClientConfig.Placement placement = module.placement();
		return new float[] {
			canvas.snap(Math.clamp(placement.x, 0, 1) * (canvas.width - size[0])),
			canvas.snap(Math.clamp(placement.y, 0, 1) * (canvas.height - size[1])),
			size[0], size[1]
		};
	}
}
