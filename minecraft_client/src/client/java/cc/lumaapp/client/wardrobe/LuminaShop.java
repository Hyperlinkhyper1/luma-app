package cc.lumaapp.client.wardrobe;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.data.LauncherInfo;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.nio.file.attribute.FileTime;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.locks.LockSupport;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/**
 * Buying with Lumina from inside the game. The game never holds anything to
 * pay with: it leaves a request in a folder, and the luma app, which has the
 * account, pays and answers there. So without a running luma nothing is
 * bought. {@code game_shop.dart} is the app's side of it.
 *
 * <p>{@code wallet.json} is the balance and the prices, there while someone is
 * signed in. {@code request.json} is the game's, {@code answer.json} the app's.
 */
public final class LuminaShop {
	private static final String WALLET = "wallet.json";
	private static final String REQUEST = "request.json";
	private static final String ANSWER = "answer.json";
	private static final long LOOK_EVERY = 1000;
	private static final long ANSWER_EVERY = 100_000_000;
	/** The app takes a request away as soon as it sees it, and answers when the server has. */
	private static final long TAKEN_WITHIN = 6_000;
	private static final long ANSWERED_WITHIN = 40_000;

	public enum Result {
		BOUGHT, TOO_LITTLE, PRICE_CHANGED, FAILED,
		/** Nobody took the request, so luma is not running. */
		NO_LUMA;

		static Result of(String id) {
			return switch (id) {
				case "bought" -> BOUGHT;
				case "too_little" -> TOO_LITTLE;
				case "price_changed" -> PRICE_CHANGED;
				default -> FAILED;
			};
		}
	}

	/** What the account has, and what things cost. */
	public record Wallet(int balance, Map<String, Integer> prices) {
		public @Nullable Integer priceOf(Cosmetic cosmetic) {
			return prices.get(cosmetic.id);
		}
	}

	/** Held by whoever waits for an answer, so that one always belongs to the last request. */
	private static final Object COUNTER = new Object();

	private static volatile @Nullable Wallet wallet;
	private static volatile boolean looking;
	private static @Nullable FileTime seen;
	private static long lookedAt;

	private LuminaShop() {
	}

	/** Null while nobody is signed in to luma. */
	public static @Nullable Wallet wallet() {
		return wallet;
	}

	private static @Nullable Path folder() {
		String path = LauncherInfo.get().luminaShop;
		return path == null || path.isBlank() ? null : Path.of(path);
	}

	/** Looks now and then whether the app changed the wallet, away from the game's own thread. */
	public static void poll() {
		long now = Util.getMillis();
		Path folder = folder();
		if (folder == null || looking || now - lookedAt < LOOK_EVERY) {
			return;
		}
		lookedAt = now;
		looking = true;
		Util.ioPool().execute(() -> {
			try {
				look(folder.resolve(WALLET));
			} finally {
				looking = false;
			}
		});
	}

	private static synchronized void look(Path file) {
		try {
			if (!Files.exists(file)) {
				wallet = null;
				seen = null;
				return;
			}
			FileTime changed = Files.getLastModifiedTime(file);
			if (changed.equals(seen)) {
				return;
			}
			JsonObject json = JsonParser.parseString(Files.readString(file)).getAsJsonObject();
			Map<String, Integer> prices = new HashMap<>();
			for (Map.Entry<String, JsonElement> price : json.getAsJsonObject("prices").entrySet()) {
				prices.put(price.getKey(), price.getValue().getAsInt());
			}
			wallet = new Wallet(json.get("balance").getAsInt(), Map.copyOf(prices));
			seen = changed;
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.warn("Could not read the Lumina wallet", e);
		}
	}

	/** Asks luma for the newest balance. Says whether luma is there at all. */
	public static CompletableFuture<Result> refresh() {
		return send(new JsonObject());
	}

	/** Buys something for the price the player agreed to, and for no other. */
	public static CompletableFuture<Result> buy(Cosmetic cosmetic, int price) {
		JsonObject request = new JsonObject();
		request.addProperty("item", cosmetic.id);
		request.addProperty("price", price);
		return send(request).thenApply(result -> {
			if (result == Result.BOUGHT) {
				Wardrobe.bought(cosmetic.id);
			}
			return result;
		});
	}

	private static CompletableFuture<Result> send(JsonObject request) {
		Path folder = folder();
		if (folder == null) {
			return CompletableFuture.completedFuture(Result.NO_LUMA);
		}
		return CompletableFuture.supplyAsync(() -> {
			synchronized (COUNTER) {
				return ask(folder, request);
			}
		}, Util.ioPool());
	}

	private static Result ask(Path folder, JsonObject request) {
		String id = UUID.randomUUID().toString();
		request.addProperty("id", id);
		request.addProperty("at", System.currentTimeMillis());
		Path sent = folder.resolve(REQUEST);
		try {
			Path fresh = folder.resolve(REQUEST + ".tmp");
			Files.writeString(fresh, request.toString());
			Files.move(fresh, sent, StandardCopyOption.REPLACE_EXISTING);
			long start = System.currentTimeMillis();
			while (System.currentTimeMillis() - start < ANSWERED_WITHIN) {
				LockSupport.parkNanos(ANSWER_EVERY);
				Result result = answer(folder.resolve(ANSWER), id);
				if (result != null) {
					look(folder.resolve(WALLET));
					return result;
				}
				// Only the one who takes the request away acts on it: once it is gone here, nothing is bought later.
				if (System.currentTimeMillis() - start > TAKEN_WITHIN && Files.deleteIfExists(sent)) {
					return Result.NO_LUMA;
				}
			}
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.warn("Could not ask luma about Lumina", e);
		}
		return Result.FAILED;
	}

	private static @Nullable Result answer(Path file, String id) {
		try {
			if (!Files.exists(file)) {
				return null;
			}
			JsonObject json = JsonParser.parseString(Files.readString(file)).getAsJsonObject();
			return json.get("id").getAsString().equals(id) ? Result.of(json.get("result").getAsString()) : null;
		} catch (IOException | RuntimeException e) {
			// The app is just replacing it.
			return null;
		}
	}
}
