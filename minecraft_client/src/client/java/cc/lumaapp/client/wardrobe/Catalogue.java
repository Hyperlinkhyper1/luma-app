package cc.lumaapp.client.wardrobe;

import cc.lumaapp.client.LumaClient;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.Reader;
import java.nio.charset.StandardCharsets;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.Map;
import net.minecraft.client.Minecraft;
import org.jspecify.annotations.Nullable;

/** The cosmetics and emotes this jar carries: the same files the launcher shows. */
public final class Catalogue {
	private static final String FOLDER = "/assets/" + LumaClient.ID + "/";
	private static @Nullable Catalogue loaded;

	public final Map<String, Cosmetic> cosmetics = new LinkedHashMap<>();
	public final Map<String, Emote> emotes = new LinkedHashMap<>();

	private Catalogue() {
	}

	public static synchronized Catalogue get() {
		if (loaded == null) {
			loaded = new Catalogue();
			loaded.read();
		}
		return loaded;
	}

	private void read() {
		try (InputStream in = open("cosmetics/catalogue.json");
			Reader reader = new InputStreamReader(in, StandardCharsets.UTF_8)) {
			JsonObject json = JsonParser.parseReader(reader).getAsJsonObject();
			for (JsonElement cosmetic : json.getAsJsonArray("cosmetics")) {
				Cosmetic read = Cosmetic.read(cosmetic.getAsJsonObject());
				cosmetics.put(read.id, read);
			}
			for (JsonElement emote : json.getAsJsonArray("emotes")) {
				Emote read = Emote.read(emote.getAsJsonObject());
				emotes.put(read.id, read);
			}
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.error("Could not read the cosmetics", e);
		}
	}

	static InputStream open(String file) throws IOException {
		InputStream in = Catalogue.class.getResourceAsStream(FOLDER + file);
		if (in == null) {
			throw new IOException(file + " is not in the jar");
		}
		return in;
	}

	static Map<String, String> names(JsonObject json) {
		Map<String, String> names = new HashMap<>();
		json.getAsJsonObject("name").entrySet().forEach(name -> names.put(name.getKey(), name.getValue().getAsString()));
		return names;
	}

	static String inOwnLanguage(Map<String, String> names) {
		String language = Minecraft.getInstance().getLanguageManager().getSelected().split("_")[0];
		return names.getOrDefault(language, names.getOrDefault("en", ""));
	}
}
