package cc.lumaapp.client.data;

import cc.lumaapp.client.LumaClient;
import com.google.gson.Gson;
import com.google.gson.JsonParseException;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;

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
				current = read;
			}
		} catch (IOException | JsonParseException | java.nio.file.InvalidPathException e) {
			LumaClient.LOGGER.warn("Could not read what the launcher left", e);
		}
	}
}
