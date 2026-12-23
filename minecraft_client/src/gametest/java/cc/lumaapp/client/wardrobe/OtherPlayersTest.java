package cc.lumaapp.client.wardrobe;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.data.LauncherInfo;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import com.mojang.authlib.GameProfile;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;
import java.util.function.Consumer;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;
import net.minecraft.client.CameraType;
import net.minecraft.client.Minecraft;
import net.minecraft.client.player.RemotePlayer;
import net.minecraft.world.entity.Entity;
import net.minecraft.world.phys.Vec3;
import org.jspecify.annotations.Nullable;

/** Meets another player of the client, with a server of its own in the place of luma's. */
final class OtherPlayersTest {
	private static final int PATIENT = 600;
	private static final UUID SAM = UUID.fromString("11111111-2222-4333-8444-555555555555");
	private static final UUID KIM = UUID.fromString("22222222-2222-4333-8444-555555555555");
	/** Someone an offline server or a plugin made up. */
	private static final UUID NOBODY = UUID.fromString("33333333-2222-3333-8444-555555555555");
	private static final String PASS = "the pass";

	private static final Map<String, JsonObject> worn = new ConcurrentHashMap<>();
	private static final Map<String, Long> revisions = new ConcurrentHashMap<>();
	private static final AtomicLong revision = new AtomicLong(System.currentTimeMillis() * 1000);
	private static final AtomicInteger requests = new AtomicInteger();
	private static final AtomicInteger proofs = new AtomicInteger();
	private static volatile String wearer = "a proof";
	private static volatile String wrong = "";
	private static volatile String self = "";
	private static final List<JsonObject> said = new CopyOnWriteArrayList<>();
	private static volatile @Nullable Consumer<String> ears;
	private static volatile boolean hungUp;

	private OtherPlayersTest() {
	}

	private static void check(boolean right, String otherwise) {
		if (!right) {
			throw new AssertionError(otherwise);
		}
	}

	private static JsonObject outfit(String... places) {
		JsonObject outfit = new JsonObject();
		for (int i = 0; i < places.length; i += 2) {
			JsonObject item = new JsonObject();
			item.addProperty("id", places[i + 1]);
			item.addProperty("variant", "");
			outfit.add(places[i], item);
		}
		return outfit;
	}

	private static void put(String player, JsonObject outfit) {
		worn.put(player, outfit);
		revisions.put(player, outfit.isEmpty() ? 0 : revision.incrementAndGet());
	}

	private static final class NotThatPlayer extends RuntimeException {
	}

	private static JsonObject answer(String what, JsonObject body) {
		JsonObject answer = new JsonObject();
		switch (what) {
			case "challenge" -> answer.addProperty("challenge", "a challenge");
			case "prove" -> {
				check(body.get("challenge").getAsString().equals("a challenge"), "Another challenge comes back");
				proofs.incrementAndGet();
				answer.addProperty("wearer", wearer);
				answer.addProperty("expiresAtMs", System.currentTimeMillis() + 60_000);
			}
			case "wear" -> {
				if (!body.get("wearer").getAsString().equals(wearer)) {
					throw new NotThatPlayer();
				}
				put(self, body.getAsJsonObject("worn"));
			}
			case "lookup" -> {
				JsonObject players = new JsonObject();
				for (Map.Entry<String, JsonElement> player : body.getAsJsonObject("players").entrySet()) {
					check(!player.getKey().equals(NOBODY.toString()), "It asks about someone without a Minecraft account");
					long now = revisions.getOrDefault(player.getKey(), 0L);
					if (now != player.getValue().getAsLong()) {
						JsonObject change = new JsonObject();
						change.addProperty("revision", now);
						change.add("worn", worn.getOrDefault(player.getKey(), new JsonObject()));
						players.add(player.getKey(), change);
					}
				}
				answer.add("players", players);
			}
			default -> throw new AssertionError("Unknown " + what);
		}
		return answer;
	}

	private static void handle(HttpExchange exchange) throws IOException {
		requests.incrementAndGet();
		int status = 200;
		String body = "";
		try {
			check(("Bearer " + PASS).equals(exchange.getRequestHeaders().getFirst("Authorization")), "The pass is missing");
			String path = exchange.getRequestURI().getPath();
			String start = "/api/v1/minecraft/cosmetics/";
			check(path.startsWith(start), "It asks for " + path);
			String sent = new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
			body = answer(path.substring(start.length()), JsonParser.parseString(sent).getAsJsonObject()).toString();
		} catch (NotThatPlayer e) {
			status = 403;
		} catch (AssertionError | RuntimeException e) {
			wrong = e.toString();
			status = 500;
		}
		byte[] bytes = body.getBytes(StandardCharsets.UTF_8);
		exchange.sendResponseHeaders(status, bytes.length == 0 ? -1 : bytes.length);
		exchange.getResponseBody().write(bytes);
		exchange.close();
	}

	private static void enter(Minecraft client, int entity, UUID id, String name, double aside) {
		RemotePlayer player = new RemotePlayer(client.level, new GameProfile(id, name));
		Vec3 ahead = Vec3.directionFromRotation(0, client.player.getYRot());
		Vec3 at = client.player.position().add(ahead.scale(3.2)).add(new Vec3(-ahead.z, 0, ahead.x).scale(aside));
		player.setId(entity);
		player.snapTo(at.x, at.y, at.z, client.player.getYRot() + 180, 0);
		player.setYHeadRot(client.player.getYRot() + 180);
		player.setYBodyRot(client.player.getYRot() + 180);
		client.level.addEntity(player);
	}

	private static boolean wears(UUID player, String... cosmetics) {
		return OtherPlayers.wornBy(player).stream().map(item -> item.cosmetic().id).sorted().toList()
			.equals(List.of(cosmetics).stream().sorted().toList());
	}

	private static SharedEmotes.Line line(Consumer<String> heard) {
		ears = heard;
		hungUp = false;
		return new SharedEmotes.Line() {
			@Override
			public void send(String message) {
				said.add(JsonParser.parseString(message).getAsJsonObject());
			}

			@Override
			public void close() {
				hungUp = true;
			}

			@Override
			public boolean isOver() {
				return hungUp;
			}
		};
	}

	private static void checkSaid(JsonObject message, String emote, UUID to) {
		check(message.get("emote").getAsString().equals(emote) && message.getAsJsonArray("to").size() == 1
			&& message.getAsJsonArray("to").get(0).getAsString().equals(to.toString()), "It says " + message);
	}

	private static void hear(UUID player, String what) {
		ears.accept("{\"player\":\"" + player.toString().replace("-", "") + "\"," + what + "}");
	}

	/** Sam is there from the start, and Kim walks up in the middle of it. */
	private static void emotes(ClientGameTestContext context) {
		context.waitFor(client -> ears != null, PATIENT);
		context.runOnClient(client -> Emotes.play(Catalogue.get().emotes.get("sit")));
		context.waitFor(client -> said.size() == 1, PATIENT);
		checkSaid(said.get(0), "sit", SAM);
		check(said.get(0).get("at").getAsDouble() < 0.5, "It says " + said);
		context.waitTicks(20);
		context.runOnClient(client -> enter(client, 900_002, KIM, "Kim", 0.9));
		context.waitFor(client -> said.size() == 2, PATIENT);
		checkSaid(said.get(1), "sit", KIM);
		check(said.get(1).get("at").getAsDouble() > 0.5, "Kim sees it from the start: " + said);
		context.runOnClient(client -> Emotes.play(Catalogue.get().emotes.get("wave")));
		context.waitFor(client -> said.size() == 3, PATIENT);
		check(said.get(2).getAsJsonArray("to").size() == 2, "Not everyone hears of the next one: " + said);
		context.runOnClient(client -> Emotes.stop());
		context.waitFor(client -> said.size() == 4, PATIENT);
		check(said.get(3).has("stop"), "It does not say that it stopped: " + said);

		check(context.computeOnClient(client -> SharedEmotes.poseOf(SAM) == null), "Sam moves by himself");
		context.waitTicks(10);
		hear(SAM, "\"emote\":\"sit\",\"at\":3");
		hear(KIM, "\"emote\":\"cheer\",\"at\":0");
		hear(KIM, "\"emote\":\"from_a_newer_client\",\"at\":0");
		context.waitTicks(9);
		check(context.computeOnClient(client -> SharedEmotes.poseOf(SAM).seconds() > 3 && SharedEmotes.poseOf(SAM).weight() == 1), "Sam does not sit");
		check(context.computeOnClient(client -> SharedEmotes.poseOf(KIM).emote().id.equals("cheer")), "Kim does not cheer");
		context.takeScreenshot("wardrobe-others-emotes");
		// A bow ends by itself, sitting when Sam says so.
		hear(KIM, "\"emote\":\"bow\",\"at\":0");
		context.waitFor(client -> SharedEmotes.poseOf(KIM) == null, PATIENT);
		check(context.computeOnClient(client -> SharedEmotes.poseOf(SAM) != null), "Sam gets up too soon");
		hear(SAM, "\"stop\":true");
		context.waitFor(client -> SharedEmotes.poseOf(SAM) == null, PATIENT);

		// Nobody is left dancing when the line is lost, and a new one follows.
		hear(SAM, "\"emote\":\"sit\",\"at\":0");
		context.waitTicks(5);
		ears = null;
		hungUp = true;
		context.waitFor(client -> SharedEmotes.poseOf(SAM) == null, PATIENT);
		context.waitFor(client -> ears != null, PATIENT);
	}

	/** {@code mine} is what the player has on: a place and what is in it, in turns. */
	static void meet(ClientGameTestContext context, String... mine) {
		HttpServer server;
		Path pass;
		try {
			server = HttpServer.create(new InetSocketAddress(InetAddress.getLoopbackAddress(), 0), 0);
			server.createContext("/", OtherPlayersTest::handle);
			server.start();
			pass = Files.createTempDirectory("luma-pass").resolve("cosmetics-pass.json");
			JsonObject json = new JsonObject();
			json.addProperty("server", "http://127.0.0.1:" + server.getAddress().getPort());
			json.addProperty("pass", PASS);
			Files.writeString(pass, json.toString());
		} catch (IOException e) {
			throw new AssertionError(e);
		}
		SharingServer.Proof before = SharingServer.proof;
		SharedEmotes.Lines dialed = SharedEmotes.lines;
		SharedEmotes.lines = (user, heard) -> line(heard);
		SharingServer.proof = (user, challenge) -> check(challenge.equals("a challenge"), "It joins " + challenge);
		try {
			self = context.computeOnClient(client -> client.getUser().getProfileId().toString());
			put(SAM.toString(), outfit("hat", "crown", "wings", "angel_wings", "top", "hoodie", "bottom", "jeans", "tail", "from_a_newer_client"));
			context.runOnClient(client -> {
				client.options.setCameraType(CameraType.FIRST_PERSON);
				LauncherInfo.get().cosmeticsPass = pass.toString();
			});
			context.waitTicks(40);
			check(requests.get() == 0, "It asks while nobody is around");
			context.runOnClient(client -> enter(client, 900_003, NOBODY, "Nobody", 5));
			context.waitTicks(40);
			check(requests.get() == 0 && ears == null, "It asks for someone without a Minecraft account");

			context.runOnClient(client -> enter(client, 900_001, SAM, "Sam", -0.9));
			context.waitFor(client -> wears(SAM, "crown", "angel_wings", "hoodie", "jeans"), PATIENT);
			context.waitFor(client -> worn.containsKey(self), PATIENT);
			check(worn.get(self).size() == mine.length / 2, "Others see " + worn.get(self));
			for (int i = 0; i < mine.length; i += 2) {
				check(worn.get(self).getAsJsonObject(mine[i]).get("id").getAsString().equals(mine[i + 1]), "Others see " + worn.get(self));
			}

			emotes(context);
			context.waitTicks(20);
			check(wears(KIM), "Someone without the client is dressed");
			context.takeScreenshot("wardrobe-others");

			put(SAM.toString(), outfit("cape", "royal_cape", "hat", "wizard_hat"));
			context.waitFor(client -> wears(SAM, "royal_cape", "wizard_hat"), PATIENT);
			context.takeScreenshot("wardrobe-others-changed");

			// Only a change of clothes is sent, on the proof there already is.
			context.runOnClient(client -> ClientConfig.get().cosmetics = false);
			context.waitFor(client -> worn.get(self).isEmpty(), PATIENT);
			context.runOnClient(client -> ClientConfig.get().cosmetics = true);
			context.waitFor(client -> !worn.get(self).isEmpty(), PATIENT);
			check(proofs.get() == 1, "It proves who it is " + proofs.get() + " times");
			wearer = "another proof";

			context.runOnClient(client -> {
				ClientConfig.get().shareCosmetics = false;
				ClientConfig.get().takeBackOutfit = true;
			});
			check(context.computeOnClient(client -> wears(SAM)), "Others stay dressed with sharing off");
			context.waitFor(client -> worn.get(self).isEmpty() && !ClientConfig.get().takeBackOutfit, PATIENT);
			int asked = requests.get();
			context.waitTicks(300);
			check(requests.get() == asked, "It asks with sharing off");
			check(hungUp, "The line stays open with sharing off");
			check(proofs.get() == 2, "It does not prove itself again when it has to");
			context.takeScreenshot("wardrobe-others-off");
			check(wrong.isEmpty(), wrong);
		} finally {
			SharingServer.proof = before;
			SharedEmotes.lines = dialed;
			server.stop(0);
			context.runOnClient(client -> {
				LauncherInfo.get().cosmeticsPass = "";
				ClientConfig.get().shareCosmetics = true;
				ClientConfig.get().takeBackOutfit = false;
				for (int id = 900_001; id <= 900_003; id++) {
					client.level.removeEntity(id, Entity.RemovalReason.DISCARDED);
				}
			});
		}
	}
}
