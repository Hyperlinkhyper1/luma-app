package cc.lumaapp.client.data;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.hud.HudModule;
import cc.lumaapp.client.scene.Season;
import cc.lumaapp.client.scene.Weather;
import cc.lumaapp.client.screenshot.ScreenshotSize;
import com.google.gson.Gson;
import com.google.gson.GsonBuilder;
import com.google.gson.JsonParseException;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.LinkedHashMap;
import java.util.Map;
import net.fabricmc.loader.api.FabricLoader;
import org.jspecify.annotations.Nullable;

/** The player's choices for this instance, in {@code config/luma-client.json}. */
public final class ClientConfig {
	private static final Gson GSON = new GsonBuilder().setPrettyPrinting().create();
	private static final int SERVERS_KEPT = 20;
	private static final int HUD_LOOK = 1;
	private static ClientConfig current = new ClientConfig();

	public boolean mainMenu = true;
	public boolean zoom = true;
	/** What the player put on in the launcher's wardrobe. */
	public boolean cosmetics = true;
	/** Players of the client see each other's outfits and emotes. */
	public boolean shareCosmetics = true;
	/** Sharing was switched off, and the server still has to hear it. */
	public boolean takeBackOutfit = false;
	public boolean widgets = true;
	/** The game's own menus in a panel, rather than over the whole window. */
	public boolean compactMenus = true;
	/** Entity models are worked out by the graphics card. */
	public boolean gpuEntities = true;
	public boolean multiplayerTab = false;
	/** luma's settings in place of the game's, from the main menu and the pause menu. */
	public boolean ownSettings = true;
	/** The season in the menu, or null for the one outside. */
	public @Nullable Season season;
	public Weather weather = Weather.SEASON;
	public float zoomStrength = 4;
	public ScreenshotSize screenshotSize = ScreenshotSize.WINDOW;
	public float hudSize = 1;
	public float hudBackground = 0.55F;
	public int hudColor = 0;
	/** 0 in a file from before the parts stood along the edges of the screen. */
	public int hudLook = 0;
	/** HUD module id to where it sits and whether it shows. */
	public Map<String, Placement> hud = new LinkedHashMap<>();
	/** Server address to when it was last joined, in epoch milliseconds. */
	public Map<String, Long> serversJoined = new LinkedHashMap<>();

	/** A place on screen as a share of the free room, so it holds at any window size. */
	public static final class Placement {
		public boolean on;
		public float x;
		public float y;

		public Placement() {
		}

		public Placement(boolean on, float x, float y) {
			this.on = on;
			this.x = x;
			this.y = y;
		}
	}

	public static ClientConfig get() {
		return current;
	}

	private static Path file() {
		return FabricLoader.getInstance().getConfigDir().resolve("luma-client.json");
	}

	public static void load() {
		try {
			if (Files.exists(file())) {
				ClientConfig read = GSON.fromJson(Files.readString(file()), ClientConfig.class);
				if (read != null) {
					if (read.hud == null) {
						read.hud = new LinkedHashMap<>();
					}
					if (read.serversJoined == null) {
						read.serversJoined = new LinkedHashMap<>();
					}
					if (read.weather == null) {
						read.weather = Weather.SEASON;
					}
					if (read.screenshotSize == null) {
						read.screenshotSize = ScreenshotSize.WINDOW;
					}
					read.hud.values().removeIf(java.util.Objects::isNull);
					read.serversJoined.values().removeIf(java.util.Objects::isNull);
					if (read.hudLook < HUD_LOOK) {
						HudModule.settleOld(read.hud);
					}
					current = read;
				}
			}
		} catch (IOException | JsonParseException e) {
			LumaClient.LOGGER.warn("Could not read the client's settings, starting with the defaults", e);
		}
		current.hudLook = HUD_LOOK;
	}

	public static void save() {
		try {
			Path target = file();
			Files.createDirectories(target.getParent());
			Path temporary = target.resolveSibling("luma-client.json.tmp");
			Files.writeString(temporary, GSON.toJson(current));
			Files.move(temporary, target, StandardCopyOption.REPLACE_EXISTING);
		} catch (IOException e) {
			LumaClient.LOGGER.warn("Could not save the client's settings", e);
		}
	}

	public void joined(String address) {
		serversJoined.put(address, System.currentTimeMillis());
		while (serversJoined.size() > SERVERS_KEPT) {
			serversJoined.remove(serversJoined.entrySet().stream().min(Map.Entry.comparingByValue()).orElseThrow().getKey());
		}
		save();
	}
}
