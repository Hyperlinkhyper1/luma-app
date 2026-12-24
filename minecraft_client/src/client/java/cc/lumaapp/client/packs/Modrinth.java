package cc.lumaapp.client.packs;

import cc.lumaapp.client.LumaClient;
import com.google.gson.JsonArray;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParseException;
import com.google.gson.JsonParser;
import java.io.IOException;
import java.io.InputStream;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.ArrayList;
import java.util.Collection;
import java.util.Comparator;
import java.util.HashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import net.fabricmc.loader.api.FabricLoader;
import org.jspecify.annotations.Nullable;

/**
 * Modrinth's public catalogue, the one the launcher uses too. It is only asked while the player looks
 * for packs, and it hears nothing about the player. Everything here waits for an answer, so it never
 * runs on the game's own thread.
 */
public final class Modrinth {
	public static final int PAGE = 20;
	private static final int LARGEST_ANSWER = 16 << 20;
	private static final Duration PATIENCE = Duration.ofSeconds(20);
	private static final HttpClient HTTP = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(10)).build();

	/** Replaced by tests, which bring their own catalogue. */
	static String api = "https://api.modrinth.com/v2";
	/** Where every file and picture has to come from. */
	static String files = "https://cdn.modrinth.com/";

	public enum Sort {
		POPULAR("relevance"), UPDATED("updated"), NEWEST("newest");

		private final String index;

		Sort(String index) {
			this.index = index;
		}
	}

	public record Project(String id, String slug, String title, String author, String description, long downloads) {
	}

	public record Page(List<Project> projects, int total) {
	}

	record PackFile(String url, String name, String sha512, long size) {
	}

	private Modrinth() {
	}

	/** This release, and the one it is a small update of: 26.4.1 runs what was made for 26.4. */
	static List<String> releases() {
		String release = FabricLoader.getInstance().getModContainer("minecraft").orElseThrow()
			.getMetadata().getVersion().getFriendlyString();
		String[] parts = release.split("\\.");
		return parts.length == 3 ? List.of(release, parts[0] + "." + parts[1]) : List.of(release);
	}

	public static Page search(PackKind kind, String query, Sort sort, int offset) throws IOException, InterruptedException {
		JsonArray versions = new JsonArray();
		releases().forEach(release -> versions.add("versions:" + release));
		JsonArray facets = new JsonArray();
		facets.add(list(List.of("project_type:" + kind.type)));
		facets.add(versions);
		if (kind == PackKind.SHADER) {
			facets.add(list(List.of("categories:" + kind.loader)));
		}
		JsonObject answer = get("/search?query=" + encode(query) + "&index=" + sort.index + "&offset=" + offset
			+ "&limit=" + PAGE + "&facets=" + encode(facets.toString())).getAsJsonObject();
		List<Project> projects = new ArrayList<>();
		for (JsonElement each : answer.getAsJsonArray("hits")) {
			JsonObject hit = each.getAsJsonObject();
			projects.add(new Project(text(hit, "project_id"), text(hit, "slug"), text(hit, "title").strip(),
				text(hit, "author"), text(hit, "description").strip(), hit.get("downloads").getAsLong()));
		}
		return new Page(projects, answer.get("total_hits").getAsInt());
	}

	/**
	 * The pictures of projects as their makers uploaded them. The ones in a search are WebP, which
	 * neither the game nor Java can read.
	 */
	public static Map<String, String> pictures(Collection<String> projects) throws IOException, InterruptedException {
		Map<String, String> found = new HashMap<>();
		for (JsonElement each : get("/projects?ids=" + encode(list(projects).toString())).getAsJsonArray()) {
			JsonObject project = each.getAsJsonObject();
			String address = text(project, "raw_icon_url");
			if (address.startsWith(files)) {
				found.put(text(project, "id"), address);
			}
		}
		return found;
	}

	static byte[] picture(String address) throws IOException, InterruptedException {
		return read(request(address).build(), 4 << 20);
	}

	/** The newest file of a project for this release, a finished version before a beta. */
	static PackFile newest(PackKind kind, String project) throws IOException, InterruptedException {
		JsonArray versions = get("/project/" + encode(project) + "/version?include_changelog=false&loaders="
			+ encode(list(List.of(kind.loader)).toString()) + "&game_versions=" + encode(list(releases()).toString())).getAsJsonArray();
		List<JsonObject> newestFirst = new ArrayList<>();
		versions.forEach(version -> newestFirst.add(version.getAsJsonObject()));
		newestFirst.sort(Comparator.comparing((JsonObject version) -> !text(version, "version_type").equals("release"))
			.thenComparing(version -> text(version, "date_published"), Comparator.reverseOrder()));
		for (JsonObject version : newestFirst) {
			PackFile file = file(version.getAsJsonArray("files"));
			if (file != null) {
				return file;
			}
		}
		throw new IOException("No file of " + project + " fits " + releases());
	}

	private static @Nullable PackFile file(JsonArray files) {
		PackFile found = null;
		for (JsonElement each : files) {
			JsonObject file = each.getAsJsonObject();
			String name = text(file, "filename");
			String url = text(file, "url");
			boolean primary = file.has("primary") && file.get("primary").getAsBoolean();
			if (isFileName(name) && url.startsWith(Modrinth.files) && (found == null || primary)) {
				found = new PackFile(url, name, text(file.getAsJsonObject("hashes"), "sha512"), file.get("size").getAsLong());
			}
		}
		return found;
	}

	/** The name comes from a stranger, so it may only be a plain zip in the folder it goes to. */
	static boolean isFileName(String name) {
		return name.toLowerCase(Locale.ROOT).endsWith(".zip") && name.length() > 4 && name.length() < 200
			&& !name.startsWith(".") && name.chars().noneMatch(c -> c < 32 || "/\\:*?\"<>|".indexOf(c) >= 0);
	}

	/** Which project each file belongs to, by its SHA-1. Files Modrinth doesn't know are left out. */
	static Map<String, String> projectsOf(Set<String> sha1s) throws IOException, InterruptedException {
		JsonObject body = new JsonObject();
		body.add("hashes", list(sha1s));
		body.addProperty("algorithm", "sha1");
		JsonObject answer = json(request(api + "/version_files").header("Content-Type", "application/json")
			.POST(HttpRequest.BodyPublishers.ofString(body.toString())).build()).getAsJsonObject();
		Map<String, String> found = new HashMap<>();
		answer.entrySet().forEach(each -> found.put(each.getKey(), text(each.getValue().getAsJsonObject(), "project_id")));
		return found;
	}

	static InputStream open(PackFile file) throws IOException, InterruptedException {
		HttpResponse<InputStream> response = HTTP.send(request(file.url).build(), HttpResponse.BodyHandlers.ofInputStream());
		if (response.statusCode() != 200) {
			response.body().close();
			throw new IOException("Modrinth answered " + response.statusCode() + " for " + file.name);
		}
		return response.body();
	}

	public static URI page(PackKind kind, Project project) {
		return URI.create("https://modrinth.com/" + kind.type + "/" + encode(project.slug));
	}

	private static JsonElement get(String path) throws IOException, InterruptedException {
		return json(request(api + path).build());
	}

	private static JsonElement json(HttpRequest request) throws IOException, InterruptedException {
		try {
			return JsonParser.parseString(new String(read(request, LARGEST_ANSWER), StandardCharsets.UTF_8));
		} catch (JsonParseException e) {
			throw new IOException(e);
		}
	}

	private static byte[] read(HttpRequest request, int atMost) throws IOException, InterruptedException {
		HttpResponse<InputStream> response = HTTP.send(request, HttpResponse.BodyHandlers.ofInputStream());
		try (InputStream in = response.body()) {
			if (response.statusCode() != 200) {
				throw new IOException("Modrinth answered " + response.statusCode());
			}
			byte[] bytes = in.readNBytes(atMost + 1);
			if (bytes.length > atMost) {
				throw new IOException("Modrinth's answer is too large");
			}
			return bytes;
		}
	}

	private static HttpRequest.Builder request(String address) {
		return HttpRequest.newBuilder(URI.create(address)).timeout(PATIENCE)
			.header("User-Agent", "luma-client/" + LumaClient.version() + " (github.com/Hyperlinkhyper1/luma-app)");
	}

	private static String encode(String text) {
		return URLEncoder.encode(text, StandardCharsets.UTF_8);
	}

	private static JsonArray list(Collection<String> values) {
		JsonArray array = new JsonArray();
		new LinkedHashSet<>(values).forEach(array::add);
		return array;
	}

	private static String text(JsonObject json, String key) {
		JsonElement value = json.get(key);
		return value == null || value.isJsonNull() ? "" : value.getAsString();
	}
}
