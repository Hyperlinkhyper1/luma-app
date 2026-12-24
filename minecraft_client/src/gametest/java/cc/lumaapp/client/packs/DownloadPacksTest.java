package cc.lumaapp.client.packs;

import cc.lumaapp.client.menu.DownloadPacksScreen;
import cc.lumaapp.client.menu.LumaTitleScreen;
import cc.lumaapp.client.menu.PacksScreen;
import com.google.gson.JsonArray;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import com.mojang.blaze3d.platform.InputConstants;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.awt.Color;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;
import java.util.List;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.Executors;
import java.util.stream.Stream;
import java.util.zip.ZipEntry;
import java.util.zip.ZipOutputStream;
import javax.imageio.ImageIO;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;

/** Downloads packs from a catalogue on this computer, with the mistakes and tricks a real one could have. */
public final class DownloadPacksTest {
	private static final int PATIENT = 400;
	private static final List<String> FIRST = List.of("good", "planted", "changed", "escaping", "slow");
	private static final int ALL = 27;
	private static final Set<String> asked = ConcurrentHashMap.newKeySet();
	private static volatile boolean broken;
	private static String home = "";

	private DownloadPacksTest() {
	}

	private static void check(boolean right, String otherwise) {
		if (!right) {
			throw new AssertionError(otherwise);
		}
	}

	/** Starts at the main menu and ends there. */
	public static void fromMenu(ClientGameTestContext context) {
		String api = Modrinth.api;
		String files = Modrinth.files;
		HttpServer server;
		try {
			server = HttpServer.create(new InetSocketAddress(InetAddress.getLoopbackAddress(), 0), 0);
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
		server.createContext("/", DownloadPacksTest::handle);
		server.setExecutor(Executors.newVirtualThreadPerTaskExecutor());
		server.start();
		home = "http://127.0.0.1:" + server.getAddress().getPort();
		Modrinth.api = home + "/v2";
		Modrinth.files = home + "/files/";
		Path folder = context.computeOnClient(client -> PackKind.RESOURCE_PACK.folder());
		Path shaders = context.computeOnClient(client -> PackKind.SHADER.folder());
		try {
			clean(folder);
			clean(shaders);
			Files.createDirectories(folder);
			Files.write(folder.resolve("test-by-hand.zip"), pack("planted"));
			run(context, folder, shaders);
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		} finally {
			Modrinth.api = api;
			Modrinth.files = files;
			server.stop(0);
			clean(folder);
			clean(shaders);
		}
	}

	private static void run(ClientGameTestContext context, Path folder, Path shaders) throws IOException {
		context.setScreen(() -> new PacksScreen(new LumaTitleScreen()));
		context.waitTicks(10);
		context.takeScreenshot("packs-with-download");
		List<String> before = chosen(context);
		check(asked.isEmpty(), "It asks before the player wants to download: " + asked);
		broken = true;
		click(context, "download");
		context.waitForScreen(DownloadPacksScreen.class);
		waitFor(context, "again");
		context.takeScreenshot("packs-download-no-answer");
		broken = false;
		click(context, "again");
		waitFor(context, "download good");
		context.waitTicks(40);
		context.takeScreenshot("packs-download");
		String release = Modrinth.releases().getFirst();
		check(asked.stream().anyMatch(each -> each.startsWith("/v2/search") && each.contains("versions:" + release)
			&& each.contains("project_type:resourcepack")), "It doesn't ask for this release: " + asked);

		waitFor(context, "use planted");
		click(context, "download good");
		waitFor(context, "use good");
		check(Files.exists(folder.resolve("test-good.zip")), "The pack is not in its folder");
		click(context, "use good");
		check(chosen(context).contains("file/test-good.zip"), "The pack was not turned on: " + chosen(context));

		click(context, "download changed");
		context.waitFor(client -> Downloads.of("changed") != null && Downloads.of("changed").failed(), PATIENT);
		click(context, "download escaping");
		context.waitFor(client -> Downloads.of("escaping") != null && Downloads.of("escaping").failed(), PATIENT);
		check(!Files.exists(folder.resolveSibling("test-escaping.zip")), "A file was put outside the folder");
		click(context, "download slow");
		context.waitFor(client -> Downloads.of("slow") != null && Downloads.of("slow").progress() > 0.2F, PATIENT);
		context.takeScreenshot("packs-download-busy");
		click(context, "cancel slow");
		waitFor(context, "download slow");
		context.waitTicks(20);
		check(names(folder).equals(List.of("test-by-hand.zip", "test-good.zip")), "Left in the folder: " + names(folder));

		for (int i = 0; i < 20; i++) {
			context.getInput().scroll(-3);
			context.waitTicks(2);
		}
		context.waitFor(client -> ((DownloadPacksScreen) client.gui.screen()).projects().size() == ALL, PATIENT);
		context.waitTicks(20);
		context.takeScreenshot("packs-download-end");

		context.getInput().typeChars("good");
		context.waitFor(client -> ((DownloadPacksScreen) client.gui.screen()).projects().equals(List.of("good")), PATIENT);
		context.getInput().pressKey(InputConstants.KEY_ESCAPE);
		waitFor(context, "download slow");

		click(context, "tab shader");
		waitFor(context, "download good-shader");
		context.waitTicks(20);
		click(context, "download good-shader");
		context.waitFor(client -> Downloads.installed(PackKind.SHADER, "good-shader") != null, PATIENT);
		context.waitTicks(5);
		context.takeScreenshot("packs-download-shaders");
		check(Files.exists(shaders.resolve("test-good-shader.zip")), "The shader pack is not in its folder");
		check(asked.stream().anyMatch(each -> each.contains("project_type:shader") && each.contains("categories:iris")),
			"It shows shader packs that Iris can't read");

		click(context, "done");
		context.waitForScreen(PacksScreen.class);
		context.waitTicks(10);
		context.takeScreenshot("packs-downloaded");
		click(context, "remove file/test-good.zip");
		check(chosen(context).equals(before), "The packs are not as they were: " + chosen(context));
		click(context, "done");
		context.waitFor(client -> client.gui.screen() instanceof LumaTitleScreen && client.gui.overlay() == null, 600);
	}

	/** The real Modrinth, which only -Ponly=modrinth asks: it needs the internet and leaves a pack of each kind behind. */
	public static void live(ClientGameTestContext context) {
		context.setScreen(() -> new PacksScreen(new LumaTitleScreen()));
		context.waitTicks(10);
		click(context, "download");
		for (PackKind kind : PackKind.values()) {
			click(context, "tab " + kind.name().toLowerCase(java.util.Locale.ROOT));
			context.waitFor(client -> !((DownloadPacksScreen) client.gui.screen()).projects().isEmpty(), 1200);
			context.waitTicks(120);
			String first = context.computeOnClient(client -> ((DownloadPacksScreen) client.gui.screen()).projects().getFirst());
			if (Downloads.installed(kind, first) == null) {
				click(context, "download " + first);
				context.waitFor(client -> Downloads.installed(kind, first) != null, 2400);
			}
			context.waitTicks(10);
			context.takeScreenshot("modrinth-" + kind.name().toLowerCase(java.util.Locale.ROOT));
			if (kind == PackKind.SHADER && net.fabricmc.loader.api.FabricLoader.getInstance().isModLoaded("iris")) {
				click(context, "use " + first);
				context.waitFor(client -> !(client.gui.screen() instanceof DownloadPacksScreen));
				context.waitTicks(20);
				context.takeScreenshot("modrinth-iris");
				context.runOnClient(client -> client.gui.screen().onClose());
				context.waitForScreen(DownloadPacksScreen.class);
			}
		}
		context.setScreen(net.minecraft.client.gui.screens.TitleScreen::new);
		context.waitTicks(5);
	}

	private static List<String> chosen(ClientGameTestContext context) {
		return context.computeOnClient(client -> (client.gui.screen() instanceof DownloadPacksScreen screen
			? screen.packs() : (PacksScreen) client.gui.screen()).chosen());
	}

	private static float[] at(ClientGameTestContext context, String id) {
		return context.computeOnClient(client -> client.gui.screen() instanceof DownloadPacksScreen screen
			? screen.middleOf(id) : ((PacksScreen) client.gui.screen()).middleOf(id));
	}

	private static void waitFor(ClientGameTestContext context, String id) {
		context.waitFor(client -> {
			try {
				((DownloadPacksScreen) client.gui.screen()).middleOf(id);
				return true;
			} catch (IllegalArgumentException e) {
				return false;
			}
		}, PATIENT);
	}

	private static void click(ClientGameTestContext context, String id) {
		float[] at = at(context, id);
		context.getInput().setCursorPos(at[0], at[1]);
		context.waitTicks(2);
		context.getInput().pressMouse(InputConstants.MOUSE_BUTTON_LEFT);
		context.waitTicks(3);
	}

	/** Only what this test makes: its own names, and downloads that were cut off. */
	private static void clean(Path folder) {
		try {
			for (String name : names(folder)) {
				Files.delete(folder.resolve(name));
			}
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
	}

	private static List<String> names(Path folder) throws IOException {
		if (!Files.isDirectory(folder)) {
			return List.of();
		}
		try (Stream<Path> files = Files.list(folder)) {
			return files.map(file -> file.getFileName().toString())
				.filter(name -> name.startsWith("test-") || name.startsWith(".luma-")).sorted().toList();
		}
	}

	private static byte[] pack(String project) {
		ByteArrayOutputStream bytes = new ByteArrayOutputStream();
		try (ZipOutputStream zip = new ZipOutputStream(bytes)) {
			ZipEntry entry = new ZipEntry("pack.mcmeta");
			entry.setTime(0);
			zip.putNextEntry(entry);
			zip.write(("{\"pack\":{\"description\":\"" + project + "\",\"pack_format\":80,\"min_format\":80,\"max_format\":9999}}")
				.getBytes(StandardCharsets.UTF_8));
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
		return bytes.toByteArray();
	}

	private static String hash(String algorithm, byte[] bytes) {
		try {
			return HexFormat.of().formatHex(MessageDigest.getInstance(algorithm).digest(bytes));
		} catch (NoSuchAlgorithmException e) {
			throw new IllegalStateException(e);
		}
	}

	private static void handle(HttpExchange exchange) throws IOException {
		String address = URLDecoder.decode(exchange.getRequestURI().toString(), StandardCharsets.UTF_8);
		asked.add(address);
		String path = exchange.getRequestURI().getPath();
		if (broken) {
			exchange.sendResponseHeaders(500, -1);
		} else if (path.equals("/v2/search")) {
			send(exchange, search(address).toString().getBytes(StandardCharsets.UTF_8));
		} else if (path.equals("/v2/projects")) {
			send(exchange, pictures(address).toString().getBytes(StandardCharsets.UTF_8));
		} else if (path.equals("/v2/version_files")) {
			send(exchange, known(new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8)));
		} else if (path.startsWith("/v2/project/")) {
			send(exchange, versions(path.split("/")[3]).toString().getBytes(StandardCharsets.UTF_8));
		} else if (path.endsWith(".png")) {
			send(exchange, picture(path.hashCode()));
		} else if (path.contains("slow")) {
			slowly(exchange);
		} else {
			send(exchange, pack(path.substring(path.lastIndexOf('/') + 1)));
		}
		exchange.close();
	}

	private static void send(HttpExchange exchange, byte[] bytes) throws IOException {
		exchange.sendResponseHeaders(200, bytes.length);
		exchange.getResponseBody().write(bytes);
	}

	private static void slowly(HttpExchange exchange) throws IOException {
		exchange.sendResponseHeaders(200, 100_000);
		try {
			for (int i = 0; i < 100; i++) {
				exchange.getResponseBody().write(new byte[1000]);
				exchange.getResponseBody().flush();
				Thread.sleep(i < 40 ? 20 : 500);
			}
		} catch (InterruptedException e) {
			throw new IOException(e);
		}
	}

	private static JsonObject search(String address) {
		boolean shader = address.contains("project_type:shader");
		int offset = Integer.parseInt(address.replaceAll(".*&offset=(\\d+).*", "$1"));
		String query = address.replaceAll(".*[?]query=([^&]*)&.*", "$1");
		JsonArray hits = new JsonArray();
		int total = 0;
		for (int i = 0; i < (shader ? 3 : ALL); i++) {
			String id = shader ? List.of("good-shader", "other-shader", "third-shader").get(i) : i < FIRST.size() ? FIRST.get(i) : "more-" + i;
			if (!id.contains(query)) {
				continue;
			}
			if (total++ < offset || hits.size() == Modrinth.PAGE) {
				continue;
			}
			JsonObject hit = new JsonObject();
			hit.addProperty("project_id", id);
			hit.addProperty("slug", id);
			hit.addProperty("title", "A pack called " + id);
			hit.addProperty("author", "Someone");
			hit.addProperty("description", "What this pack does, told in a sentence that is long enough to need a second line on its card");
			hit.addProperty("downloads", 55_086_442L >> i);
			hits.add(hit);
		}
		JsonObject answer = new JsonObject();
		answer.add("hits", hits);
		answer.addProperty("total_hits", total);
		return answer;
	}

	private static JsonArray pictures(String address) {
		JsonArray projects = new JsonArray();
		JsonParser.parseString(address.substring(address.indexOf('['))).getAsJsonArray().forEach(id -> {
			JsonObject project = new JsonObject();
			project.addProperty("id", id.getAsString());
			project.addProperty("raw_icon_url", id.getAsString().equals("more-6") ? null : home + "/files/" + id.getAsString() + ".png");
			projects.add(project);
		});
		return projects;
	}

	private static byte[] known(String body) {
		JsonObject answer = new JsonObject();
		String planted = hash("SHA-1", pack("planted"));
		if (body.contains(planted)) {
			JsonObject version = new JsonObject();
			version.addProperty("project_id", "planted");
			answer.add(planted, version);
		}
		return answer.toString().getBytes(StandardCharsets.UTF_8);
	}

	private static JsonArray versions(String project) {
		JsonArray versions = new JsonArray();
		versions.add(version(project, "beta", "2026-12-01T00:00:00Z", "test-beta.zip"));
		versions.add(version(project, "release", "2025-01-01T00:00:00Z", "test-older.zip"));
		versions.add(version(project, "release", "2026-11-01T00:00:00Z",
			project.equals("escaping") ? "../test-escaping.zip" : "test-" + project + ".zip"));
		if (project.equals("escaping")) {
			versions.remove(1);
			versions.remove(0);
		}
		return versions;
	}

	private static JsonObject version(String project, String type, String date, String name) {
		byte[] bytes = pack(project);
		boolean slow = project.equals("slow");
		JsonObject hashes = new JsonObject();
		hashes.addProperty("sha512", hash("SHA-512", project.equals("changed") ? new byte[1] : bytes));
		JsonObject file = new JsonObject();
		file.add("hashes", hashes);
		file.addProperty("url", home + "/files/" + project);
		file.addProperty("filename", name);
		file.addProperty("primary", true);
		file.addProperty("size", slow ? 100_000 : bytes.length);
		JsonArray files = new JsonArray();
		files.add(file);
		JsonObject version = new JsonObject();
		version.addProperty("version_type", type);
		version.addProperty("date_published", date);
		version.add("files", files);
		return version;
	}

	private static byte[] picture(int seed) throws IOException {
		BufferedImage image = new BufferedImage(64, 64, BufferedImage.TYPE_INT_RGB);
		for (int i = 0; i < 64 * 64; i++) {
			image.setRGB(i % 64, i / 64, Color.HSBtoRGB((seed & 0xFF) / 255F, 0.5F, 0.4F + (i % 64 + i / 64) / 220F));
		}
		ByteArrayOutputStream out = new ByteArrayOutputStream();
		ImageIO.write(image, "png", out);
		return out.toByteArray();
	}
}
