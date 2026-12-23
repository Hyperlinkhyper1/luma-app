package cc.lumaapp.client.wardrobe;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.data.LauncherInfo;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import com.mojang.authlib.exceptions.AuthenticationException;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.net.http.WebSocket;
import java.net.http.WebSocketHandshakeException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.util.List;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CompletionStage;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;
import java.util.function.Consumer;
import net.minecraft.client.Minecraft;
import net.minecraft.client.User;
import org.jspecify.annotations.Nullable;

/**
 * luma's server, as far as the game talks to it: about who wears what and does which emote. The
 * launcher leaves a pass that opens nothing else, and takes it away when its
 * user signs out. Without one, nothing is asked. Everything here waits for an
 * answer, so it never runs on the game's own thread.
 */
final class SharingServer {
	/** Not HTTP/2: asking a server without TLS for that hides the request's body from luma's. */
	private static final HttpClient HTTP = HttpClient.newBuilder()
		.version(HttpClient.Version.HTTP_1_1).connectTimeout(Duration.ofSeconds(5)).build();
	private static final Duration PATIENCE = Duration.ofSeconds(12);
	private static final List<String> THIS_COMPUTER = List.of("localhost", "127.0.0.1", "[::1]");
	/** A Minecraft account someone signed in to. Names on an offline server and most NPCs have another version. */
	static final int REAL_ACCOUNT = 4;

	/** Shows Mojang that the player is signed in, the way joining a server does. */
	interface Proof {
		void join(User user, String challenge) throws AuthenticationException;
	}

	/** Replaced by tests, which have no Minecraft account. */
	static Proof proof = (user, challenge) -> {
		if (user.getProfileId().version() != REAL_ACCOUNT) {
			throw new AuthenticationException("Not signed in to a Minecraft account");
		}
		Minecraft.getInstance().services().sessionService().joinServer(user.getProfileId(), user.getAccessToken(), challenge);
	};

	/** What the server answered instead of what was asked for. */
	static final class Refused extends IOException {
		final int status;

		Refused(int status) {
			super("luma's server answered " + status);
			this.status = status;
		}
	}

	record Wearer(String token, long expiresAt, long madeAt) {
		boolean isValid() {
			return System.currentTimeMillis() < expiresAt;
		}

		boolean isNew() {
			return System.currentTimeMillis() - madeAt < 5_000;
		}
	}

	private final String address;
	private final String pass;

	private SharingServer(String address, String pass) {
		this.address = address;
		this.pass = pass;
	}

	/** Null while the launcher's user has no account that may use the server. */
	static @Nullable SharingServer open() throws IOException {
		String path = LauncherInfo.get().cosmeticsPass;
		if (path == null || path.isBlank() || !Files.exists(Path.of(path))) {
			return null;
		}
		JsonObject json = JsonParser.parseString(Files.readString(Path.of(path))).getAsJsonObject();
		String address = json.get("server").getAsString();
		URI uri = URI.create(address);
		if (!"https".equals(uri.getScheme()) && !THIS_COMPUTER.contains(uri.getHost())) {
			return null;
		}
		return new SharingServer(address, json.get("pass").getAsString());
	}

	private JsonObject post(String what, JsonObject body) throws IOException, InterruptedException {
		HttpRequest request = HttpRequest.newBuilder(URI.create(address + "/api/v1/minecraft/cosmetics/" + what))
			.timeout(PATIENCE)
			.header("Authorization", "Bearer " + pass)
			.header("Content-Type", "application/json")
			.header("User-Agent", "luma-client/" + LumaClient.version())
			.POST(HttpRequest.BodyPublishers.ofString(body.toString()))
			.build();
		HttpResponse<String> response = HTTP.send(request, HttpResponse.BodyHandlers.ofString());
		if (response.statusCode() != 200) {
			throw new Refused(response.statusCode());
		}
		return JsonParser.parseString(response.body()).getAsJsonObject();
	}

	/** The outfits that are no longer at the revision in {@code players}, by the same ids. */
	JsonObject changed(JsonObject players) throws IOException, InterruptedException {
		JsonObject body = new JsonObject();
		body.add("players", players);
		return post("lookup", body).getAsJsonObject("players");
	}

	/** The Minecraft session goes to Mojang only: the server just hears from them that it is this player. */
	Wearer prove(User user) throws IOException, InterruptedException, AuthenticationException {
		String challenge = post("challenge", new JsonObject()).get("challenge").getAsString();
		proof.join(user, challenge);
		JsonObject body = new JsonObject();
		body.addProperty("name", user.getName());
		body.addProperty("challenge", challenge);
		JsonObject proven = post("prove", body);
		return new Wearer(proven.get("wearer").getAsString(), proven.get("expiresAtMs").getAsLong(), System.currentTimeMillis());
	}

	void wear(Wearer wearer, JsonObject worn) throws IOException, InterruptedException {
		JsonObject body = new JsonObject();
		body.addProperty("wearer", wearer.token());
		body.add("worn", worn);
		post("wear", body);
	}

	/** Opens the line emotes come and go over. */
	SharedEmotes.Line live(Wearer wearer, Consumer<String> heard) throws IOException, InterruptedException {
		Live live = new Live(heard);
		try {
			live.socket = HTTP.newWebSocketBuilder()
				.connectTimeout(PATIENCE)
				.header("Authorization", "Bearer " + pass)
				.header("X-Luma-Wearer", wearer.token())
				.header("User-Agent", "luma-client/" + LumaClient.version())
				.buildAsync(URI.create(address.replaceFirst("^http", "ws") + "/api/v1/minecraft/cosmetics/live"), live)
				.get(PATIENCE.toSeconds() * 2, TimeUnit.SECONDS);
			return live;
		} catch (ExecutionException e) {
			if (e.getCause() instanceof WebSocketHandshakeException refused && refused.getResponse() != null) {
				throw new Refused(refused.getResponse().statusCode());
			}
			throw new IOException(e.getCause());
		} catch (TimeoutException e) {
			throw new IOException(e);
		}
	}

	private static final class Live implements WebSocket.Listener, SharedEmotes.Line {
		private static final int LONGEST_MESSAGE = 4096;
		private final Consumer<String> heard;
		private final StringBuilder message = new StringBuilder();
		private volatile boolean over;
		private @Nullable WebSocket socket;
		/** Messages go one after the other. */
		private CompletableFuture<?> sending = CompletableFuture.completedFuture(null);

		private Live(Consumer<String> heard) {
			this.heard = heard;
		}

		@Override
		public @Nullable CompletionStage<?> onText(WebSocket socket, CharSequence data, boolean last) {
			if (message.length() + data.length() > LONGEST_MESSAGE) {
				over = true;
				socket.abort();
				return null;
			}
			message.append(data);
			if (last) {
				String whole = message.toString();
				message.setLength(0);
				try {
					heard.accept(whole);
				} catch (RuntimeException e) {
					LumaClient.LOGGER.warn("Could not read an emote", e);
				}
			}
			socket.request(1);
			return null;
		}

		@Override
		public @Nullable CompletionStage<?> onClose(WebSocket socket, int status, String reason) {
			over = true;
			return null;
		}

		@Override
		public void onError(WebSocket socket, Throwable error) {
			over = true;
		}

		@Override
		public synchronized void send(String text) {
			sending = sending.thenCompose(before -> socket.sendText(text, true)).whenComplete((done, error) -> over |= error != null);
		}

		@Override
		public synchronized void close() {
			over = true;
			sending = sending.thenCompose(before -> socket.sendClose(WebSocket.NORMAL_CLOSURE, ""));
		}

		@Override
		public boolean isOver() {
			return over;
		}
	}
}
