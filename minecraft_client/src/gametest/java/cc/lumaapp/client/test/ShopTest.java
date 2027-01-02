package cc.lumaapp.client.test;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.data.LauncherInfo;
import cc.lumaapp.client.menu.LumaTitleScreen;
import cc.lumaapp.client.menu.ShopScreen;
import cc.lumaapp.client.scene.Look;
import cc.lumaapp.client.scene.PlacesTest;
import cc.lumaapp.client.scene.SceneRenderer;
import cc.lumaapp.client.scene.Season;
import cc.lumaapp.client.scene.Shop;
import cc.lumaapp.client.scene.Weather;
import cc.lumaapp.client.wardrobe.Catalogue;
import cc.lumaapp.client.wardrobe.Cosmetic;
import cc.lumaapp.client.wardrobe.LuminaShop;
import cc.lumaapp.client.wardrobe.Slot;
import cc.lumaapp.client.wardrobe.Wardrobe;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import com.mojang.blaze3d.platform.InputConstants;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.List;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;

/** Walks into the shops of the village, looks around, tries things on and buys one. The luma app is made up here. */
final class ShopTest {
	private static final int PATIENT = 1200;
	private static final int PRICE = 250;

	private static Path folder;
	private static volatile int balance = 600;
	private static volatile boolean open = true;
	private static volatile int sold;

	private ShopTest() {
	}

	private static void check(boolean right, String otherwise) {
		if (!right) {
			throw new AssertionError(otherwise);
		}
	}

	static void fromMenu(ClientGameTestContext context) {
		PlacesTest.everythingCanBeReached();
		try {
			prepare(context);
		} catch (IOException e) {
			throw new AssertionError(e);
		}
		Thread luma = Thread.ofVirtual().start(ShopTest::luma);
		String wardrobe = context.computeOnClient(client -> LauncherInfo.get().wardrobe);
		context.runOnClient(client -> {
			LauncherInfo.get().wardrobe = folder.resolve("wardrobe.json").toString();
			LauncherInfo.get().wardrobeOwned = folder.resolve("owned.json").toString();
			LauncherInfo.get().luminaShop = folder.toString();
			ClientConfig.get().season = Season.WINTER;
			ClientConfig.get().weather = Weather.SEASON;
		});
		context.waitFor(client -> new Look(Season.WINTER, Weather.SEASON).equals(SceneRenderer.INSTANCE.shown()), 400);
		context.waitTicks(20);

		enter(context, Shop.CLOTHES, true);
		lookAround(context);
		buy(context);
		leave(context, true);
		for (Shop shop : new Shop[] {Shop.HATS, Shop.WONDERS}) {
			enter(context, shop, false);
			click(context, shop == Shop.HATS ? "stand 6" : "stand 1");
			context.waitFor(client -> shop(client.gui.screen()).browsing(), PATIENT);
			context.waitTicks(40);
			context.takeScreenshot("shop-" + shop.id + "-browsing");
			leave(context, false);
		}
		luma.interrupt();
		context.runOnClient(client -> {
			LauncherInfo.get().wardrobe = wardrobe;
			LauncherInfo.get().wardrobeOwned = "";
			LauncherInfo.get().luminaShop = "";
			ClientConfig.get().season = null;
		});
	}

	private static void prepare(ClientGameTestContext context) throws IOException {
		folder = Files.createTempDirectory("luma-shop");
		Files.writeString(folder.resolve("wardrobe.json"), """
			{"version":1,"active":"a","outfits":[{"id":"a","name":"","worn":{}}],"wheel":[null,null,null,null,null,null,null,null]}""");
		Files.writeString(folder.resolve("owned.json"), """
			{"owned":["jeans"]}""");
		wallet();
	}

	private static void replace(String name, String content) throws IOException {
		Path fresh = folder.resolve(name + ".fresh");
		Files.writeString(fresh, content);
		Files.move(fresh, folder.resolve(name), StandardCopyOption.REPLACE_EXISTING);
	}

	private static void wallet() throws IOException {
		JsonObject prices = new JsonObject();
		Catalogue.get().cosmetics.keySet().forEach(id -> prices.addProperty(id, PRICE));
		JsonObject wallet = new JsonObject();
		wallet.addProperty("balance", balance);
		wallet.add("prices", prices);
		replace("wallet.json", wallet.toString());
	}

	/** Does what the luma app does with a request. */
	private static void luma() {
		try {
			while (true) {
				Thread.sleep(50);
				Path request = folder.resolve("request.json");
				if (!open || !Files.exists(request)) {
					continue;
				}
				Path taken = folder.resolve("request.taken");
				Files.move(request, taken, StandardCopyOption.REPLACE_EXISTING);
				JsonObject json = JsonParser.parseString(Files.readString(taken)).getAsJsonObject();
				String result = "bought";
				if (json.has("item")) {
					Thread.sleep(400);
					check(json.get("price").getAsInt() == PRICE, "Pays " + json.get("price"));
					if (balance < PRICE) {
						result = "too_little";
					} else {
						balance -= PRICE;
						sold++;
						wallet();
					}
				}
				replace("answer.json", "{\"id\":" + json.get("id") + ",\"result\":\"" + result + "\"}");
			}
		} catch (InterruptedException e) {
			// The test is done.
		} catch (IOException e) {
			throw new AssertionError(e);
		}
	}

	private static ShopScreen shop(Object screen) {
		return (ShopScreen) screen;
	}

	private static void click(ClientGameTestContext context, String id) {
		float[] at = context.computeOnClient(client -> client.gui.screen() instanceof ShopScreen shop
			? shop.middleOf(id) : ((LumaTitleScreen) client.gui.screen()).middleOf(id));
		context.getInput().setCursorPos(at[0], at[1]);
		context.waitTicks(4);
		context.getInput().pressMouse(InputConstants.MOUSE_BUTTON_LEFT);
		context.waitTicks(3);
	}

	private static boolean shows(LumaTitleScreen menu, String id) {
		try {
			menu.middleOf(id);
			return true;
		} catch (IllegalArgumentException e) {
			return false;
		}
	}

	private static void enter(ClientGameTestContext context, Shop shop, boolean onFoot) {
		String id = "house " + shop.id;
		float[] free = context.computeOnClient(client -> new float[] {client.getWindow().getScreenWidth() / 2.0F, client.getWindow().getScreenHeight() * 0.3F});
		context.getInput().setCursorPos(free[0], free[1]);
		context.waitFor(client -> shows((LumaTitleScreen) client.gui.screen(), id), PATIENT);
		context.waitTicks(30);
		float[] at = context.computeOnClient(client -> ((LumaTitleScreen) client.gui.screen()).middleOf(id));
		context.getInput().setCursorPos(at[0], at[1]);
		context.waitTicks(20);
		context.takeScreenshot("shop-" + shop.id + "-sign");
		context.getInput().pressMouse(InputConstants.MOUSE_BUTTON_LEFT);
		context.waitTicks(25);
		context.takeScreenshot("shop-" + shop.id + "-on-the-way");
		if (onFoot) {
			context.waitTicks(30);
			context.takeScreenshot("shop-" + shop.id + "-at-the-door");
			context.waitTicks(12);
			context.takeScreenshot("shop-" + shop.id + "-going-in");
			context.waitTicks(6);
			context.takeScreenshot("shop-" + shop.id + "-in-the-doorway");
		} else {
			context.getInput().pressMouse(InputConstants.MOUSE_BUTTON_LEFT);
		}
		context.waitFor(client -> client.gui.screen() instanceof ShopScreen, PATIENT);
		context.waitTicks(50);
		context.takeScreenshot("shop-" + shop.id);
	}

	private static void lookAround(ClientGameTestContext context) {
		float before = context.computeOnClient(client -> shop(client.gui.screen()).walker().x());
		context.getInput().holdKeyFor(InputConstants.KEY_D, 12);
		float after = context.computeOnClient(client -> shop(client.gui.screen()).walker().x());
		check(after > before + 1, "Walked from " + before + " to " + after);
		context.getInput().holdKeyFor(InputConstants.KEY_W, 60);
		float z = context.computeOnClient(client -> shop(client.gui.screen()).walker().z());
		check(z > 3 && z < 11, "Ended up at " + z);
		context.waitTicks(4);
		context.takeScreenshot("shop-walked");
		click(context, "stand 0");
		context.waitFor(client -> shop(client.gui.screen()).browsing(), PATIENT);
		context.waitTicks(50);
		context.takeScreenshot("shop-browsing");
	}

	private static boolean wornIs(Cosmetic cosmetic) {
		var worn = Wardrobe.wornOn(cosmetic.slot);
		return worn != null && worn.cosmetic() == cosmetic;
	}

	private static void buy(ClientGameTestContext context) {
		List<Cosmetic> tops = context.computeOnClient(client -> Catalogue.get().cosmetics.values().stream().filter(c -> c.slot == Slot.TOP).toList());
		context.runOnClient(client -> client.gui.screen().mouseScrolled(0, 0, 0, 50));
		context.waitTicks(20);
		Cosmetic top = tops.get(1);
		click(context, "sell " + top.id);
		context.waitTicks(30);
		context.takeScreenshot("shop-trying");
		check(!context.computeOnClient(client -> wornIs(top)), "What is only tried on is worn for good");
		try {
			check(!Files.readString(folder.resolve("wardrobe.json")).contains(top.id), "What is only tried on was saved");
		} catch (IOException e) {
			throw new AssertionError(e);
		}
		click(context, "shop buy");
		context.waitTicks(10);
		context.takeScreenshot("shop-question");
		click(context, "answer no");
		context.waitTicks(20);
		check(sold == 0, "Bought without a yes");
		click(context, "shop buy");
		click(context, "answer yes");
		context.waitFor(client -> Wardrobe.owns(top) && wornIs(top), PATIENT);
		check(sold == 1, "Sold " + sold + " times");
		context.waitFor(client -> LuminaShop.wallet().balance() == 600 - PRICE, PATIENT);
		context.waitTicks(14);
		context.takeScreenshot("shop-bought");

		open = false;
		click(context, "sell " + tops.get(2).id);
		click(context, "shop buy");
		click(context, "answer yes");
		context.waitTicks(170);
		context.takeScreenshot("shop-without-luma");
		check(!Files.exists(folder.resolve("request.json")), "A request is left behind for later");
		open = true;
		context.waitTicks(10);
		check(sold == 1, "Bought after luma was gone");
	}

	private static void leave(ClientGameTestContext context, boolean look) {
		context.getInput().pressKey(InputConstants.KEY_ESCAPE);
		context.waitTicks(3);
		context.getInput().pressKey(InputConstants.KEY_ESCAPE);
		context.waitFor(client -> client.gui.screen() instanceof LumaTitleScreen, PATIENT);
		context.waitTicks(30);
		if (look) {
			context.takeScreenshot("shop-back-in-the-village");
		}
		context.waitTicks(130);
	}
}
