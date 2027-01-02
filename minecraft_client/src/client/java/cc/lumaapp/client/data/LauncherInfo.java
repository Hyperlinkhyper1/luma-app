package cc.lumaapp.client.data;

import cc.lumaapp.client.LumaClient;
import com.google.gson.Gson;
import com.google.gson.JsonParseException;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import org.jspecify.annotations.Nullable;

/**
 * What luma's launcher tells the game about the instance it started. The
 * launcher writes the file and names it in the {@code luma.client.info}
 * property. Without it the client still works, it just knows less.
 */
public final class LauncherInfo {
	private static LauncherInfo current = new LauncherInfo();

	public String instanceName = "";
	public long playTimeSeconds;
	public int launches;
	/** All instances of the launcher together; null when it did not say. */
	public @Nullable Everything launcher;
	/** The file the launcher's wardrobe is saved in. */
	public String wardrobe = "";
	/** The file that lists which cosmetics the launcher's user owns. */
	public String wardrobeOwned = "";
	/** The file with the pass for luma's server, there only while the launcher's user may use it. */
	public String cosmeticsPass = "";

	/** The folder in which the client and the luma app talk about buying with Lumina. */
	public String luminaShop = "";

	/** What every instance adds up to, and where their worlds are. */
	public static final class Everything {
		public long playTimeSeconds;
		public int launches;
		public int instances;
		public List<String> saves = List.of();
		public List<String> players = List.of();
	}

	public static LauncherInfo get() {
		return current;
	}

	public static void load() {
		String path = System.getProperty("luma.client.info");
		if (path == null || path.isBlank()) {
			return;
		}
		try {
			LauncherInfo read = new Gson().fromJson(Files.readString(Path.of(path)), LauncherInfo.class);
			if (read != null) {
				if (read.instanceName == null) {
					read.instanceName = "";
				}
				if (read.cosmeticsPass == null) {
					read.cosmeticsPass = "";
				}
				if (read.luminaShop == null) {
					read.luminaShop = "";
				}
				if (read.launcher != null && (read.launcher.saves == null || read.launcher.players == null)) {
					read.launcher = null;
				}
				current = read;
			}
		} catch (IOException | JsonParseException | java.nio.file.InvalidPathException e) {
			LumaClient.LOGGER.warn("Could not read what the launcher left", e);
		}
	}
}
