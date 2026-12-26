package cc.lumaapp.client.wardrobe;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.data.LauncherInfo;
import cc.lumaapp.client.menu.EmoteWheel;
import cc.lumaapp.client.menu.LumaTitleScreen;
import com.google.gson.JsonArray;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import com.mojang.blaze3d.platform.InputConstants;
import com.mojang.blaze3d.vertex.PoseStack;
import com.mojang.blaze3d.vertex.VertexConsumer;
import java.io.IOException;
import java.io.InputStreamReader;
import java.lang.reflect.Proxy;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.Map;
import java.util.Objects;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;
import net.fabricmc.fabric.api.client.gametest.v1.context.TestSingleplayerContext;
import net.minecraft.client.CameraType;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.screens.TitleScreen;
import net.minecraft.client.gui.screens.inventory.InventoryScreen;
import net.minecraft.client.model.geom.ModelLayers;
import net.minecraft.client.model.geom.ModelPart;
import net.minecraft.client.model.player.PlayerModel;
import org.joml.Vector3f;
import org.jspecify.annotations.Nullable;

/** Puts on outfits the way the launcher does, and does every emote. */
public final class WardrobeTest {
	private static final int PATIENT = 4000;
	private static final Map<String, String> EVERYTHING = Map.ofEntries(
		Map.entry("hat", "top_hat"), Map.entry("face", "round_glasses"), Map.entry("neck", "scarf"),
		Map.entry("top", "hoodie"), Map.entry("bottom", "jeans"), Map.entry("boots", "sneakers"),
		Map.entry("gloves", "boxing_gloves"), Map.entry("wings", "angel_wings"), Map.entry("shoulder", "owl"),
		Map.entry("pet", "ghost"));
	private static final Map<String, String> KNIGHT = Map.of(
		"hat", "crown", "cape", "royal_cape", "gloves", "crystal_gauntlets", "bottom", "pleated_skirt",
		"boots", "winged_boots", "tail", "fox_tail", "aura", "energy_rings", "neck", "moon_pendant");

	private static final Map<String, String> WILD = Map.of(
		"face", "half_void", "top", "lamplight_coat", "belt", "gem_belt", "bottom", "lava_trousers", "boots", "bee_slippers",
		"wings", "canopy_wings");
	private static final Map<String, String> WILDER = Map.of(
		"hat", "squid_hat", "top", "blossom_hoodie", "bottom", "kitten_pyjamas");
	private static final Map<String, String> RAINY = Map.of(
		"hat", "toadstool_hat", "neck", "bell_collar", "top", "raincoat", "bottom", "koi_trousers", "boots", "duck_slippers",
		"back", "snail_shell", "shoulder", "little_frog", "pet", "moon_jellyfish", "aura", "bubbles");
	private static final Map<String, String> TINKERER = Map.of(
		"hat", "chef_hat", "face", "raven_mask", "belt", "potion_belt", "boots", "rocket_boots", "gloves", "star_bracers",
		"wings", "stained_glass_wings", "tail", "squirrel_tail", "pet", "little_ufo", "aura", "music_notes");
	private static final Map<String, String> TRAVELLER = Map.of("belt", "tool_belt", "cape", "waterfall_cape", "back", "umbrella");

	private static Path file;

	private WardrobeTest() {
	}

	private static void check(boolean right, String otherwise) {
		if (!right) {
			throw new AssertionError(otherwise);
		}
	}

	/** Saves an outfit like the launcher, which replaces the file whole, and waits until the game has it on. */
	private static void wear(ClientGameTestContext context, Map<String, String> outfit) {
		JsonObject worn = new JsonObject();
		outfit.forEach((slot, id) -> {
			JsonObject item = new JsonObject();
			item.addProperty("id", id);
			item.addProperty("variant", "");
			worn.add(slot, item);
		});
		String json = """
			{"version":1,"active":"b","outfits":[{"id":"a","name":"","worn":{"hat":{"id":"beanie","variant":"red"}}},
			{"id":"b","name":"Test","worn":%s}],"wheel":["wave","clap",null,"groove","dab","gone","bow","sit"]}""".formatted(worn);
		try {
			if (file == null) {
				file = Files.createTempDirectory("luma-wardrobe").resolve("wardrobe.json");
			}
			Path fresh = file.resolveSibling("wardrobe.json.tmp");
			Files.writeString(fresh, json);
			Files.move(fresh, file, StandardCopyOption.REPLACE_EXISTING);
		} catch (IOException e) {
			throw new AssertionError(e);
		}
		context.runOnClient(client -> LauncherInfo.get().wardrobe = file.toString());
		context.waitFor(client -> Wardrobe.worn().size() == outfit.size()
			&& Wardrobe.worn().stream().allMatch(w -> outfit.containsValue(w.cosmetic().id)), PATIENT);
	}

	/** The numbers the launcher worked out for the same emotes and cosmetics. */
	public static void sameAsLauncher(ClientGameTestContext context) {
		JsonObject reference;
		try (var in = new InputStreamReader(
			Objects.requireNonNull(WardrobeTest.class.getResourceAsStream("/wardrobe.json")), StandardCharsets.UTF_8)) {
			reference = JsonParser.parseReader(in).getAsJsonObject();
		} catch (IOException e) {
			throw new AssertionError(e);
		}
		context.runOnClient(client -> {
			for (JsonElement pose : reference.getAsJsonArray("poses")) {
				checkPose(client, pose.getAsJsonObject());
			}
			float seconds = reference.get("seconds").getAsFloat();
			float drape = reference.get("drape").getAsFloat();
			for (JsonElement shape : reference.getAsJsonArray("shapes")) {
				checkShape(client, shape.getAsJsonObject(), seconds, drape);
			}
			for (JsonElement aura : reference.getAsJsonArray("auras")) {
				checkShape(client, aura.getAsJsonObject(), seconds, drape);
			}
		});
	}

	/** Gloves on one hand are drawn and shared that way, and only gloves have a hand. */
	private static void oneGlove(String hand, Bone arm) {
		String outfit = """
			{"gloves":{"id":"boxing_gloves","variant":"red","hand":"%s"}}""".formatted(hand);
		try {
			JsonObject saved = JsonParser.parseString(outfit).getAsJsonObject();
			Worn gloves = Worn.readAll(saved).getFirst();
			check(!gloves.parts().isEmpty() && gloves.parts().stream().allMatch(part -> part.bone == arm), "The " + hand + " glove is elsewhere");
			check(gloves.toJson().equals(saved.getAsJsonObject("gloves")), "Others see " + gloves.toJson());
			Worn hat = Worn.readAll(JsonParser.parseString(outfit.replace("boxing_gloves", "crown").replace("gloves", "hat")).getAsJsonObject()).getFirst();
			check(hat.parts().size() == hat.cosmetic().parts.size(), "A hat is on one hand");
		} catch (IOException e) {
			throw new AssertionError(e);
		}
	}

	private static void checkPose(Minecraft client, JsonObject wanted) {
		Emote emote = Catalogue.get().emotes.get(wanted.get("emote").getAsString());
		PlayerModel model = posed(client, false, new EmotePose(emote, wanted.get("seconds").getAsDouble(), wanted.get("weight").getAsFloat()));
		for (Map.Entry<String, JsonElement> point : wanted.getAsJsonObject("points").entrySet()) {
			Bone bone = Bone.of(point.getKey());
			PoseStack stack = new PoseStack();
			model.root().translateAndRotate(stack);
			ModelPart part = bone.in(model);
			if (bone != Bone.ROOT) {
				part.translateAndRotate(stack);
			}
			Vector3f at = stack.last().pose().transformPosition(
				new Vector3f(3 - bone.originX, bone.originY - 15, -2).div(16));
			near(point.getValue().getAsJsonArray(), new float[] {at.x * 16, 24 - at.y * 16, -at.z * 16},
				emote.id + " " + wanted.get("seconds") + " " + bone, 0.02F);
		}
	}

	private static PlayerModel posed(Minecraft client, boolean slim, @Nullable EmotePose pose) {
		var model = new PlayerModel(client.getModelManager().entityModels().get().bakeLayer(slim ? ModelLayers.PLAYER_SLIM : ModelLayers.PLAYER), slim);
		if (pose != null) {
			pose.apply(model);
		}
		for (Bone bone : Bone.values()) {
			if (bone != Bone.ROOT && bone != Bone.TORSO) {
				// The game's legs sit a tenth of a pixel further in than the launcher's.
				ModelPart part = bone.in(model);
				part.x += bone.originX - part.getInitialPose().x();
				part.y += 24 - bone.originY - part.getInitialPose().y();
			}
		}
		return model;
	}

	/** A cosmetic on someone who stands still, or an aura that stays out of the way of an emote. */
	private static void checkShape(Minecraft client, JsonObject wanted, float seconds, float drape) {
		Cosmetic cosmetic = Catalogue.get().cosmetics.get(wanted.get("cosmetic").getAsString());
		boolean slim = wanted.get("slim").getAsBoolean();
		EmotePose pose = wanted.has("emote")
			? new EmotePose(Catalogue.get().emotes.get(wanted.get("emote").getAsString()), wanted.get("at").getAsDouble(), 1)
			: null;
		PlayerModel model = posed(client, slim, pose);
		PoseStack stack = new PoseStack();
		model.root().translateAndRotate(stack);
		Motion motion = new Motion(seconds, drape, 0, Limbs.of(model, stack, slim));
		double[] sum = new double[8];
		int[] corners = {0};
		int[] texels = {1, cosmetic.frames};
		for (Cosmetic.Part part : cosmetic.parts) {
			VertexConsumer adding = (VertexConsumer) Proxy.newProxyInstance(
				WardrobeTest.class.getClassLoader(), new Class<?>[] {VertexConsumer.class}, (proxy, method, given) -> {
					check(given.length == 11, "Unexpected " + method);
					int weight = 1 + corners[0]++ % 13;
					float[] corner = {
						(float) given[0] * 16, 24 - (float) given[1] * 16, -(float) given[2] * 16,
						(float) given[8], -(float) given[9], -(float) given[10], (float) given[4], (float) given[5] * texels[1]
					};
					for (int i = 0; i < corner.length; i++) {
						sum[i] += corner[i] * weight;
					}
					return null;
				});
			stack.pushPose();
			if (part.bone != Bone.ROOT) {
				part.bone.in(model).translateAndRotate(stack);
			}
			part.draw(stack.last(), adding, texels, cosmetic.frameTop(seconds, texels[1]), slim, motion, 0, 0);
			stack.popPose();
		}
		check(corners[0] == wanted.get("corners").getAsInt(), cosmetic.id + " has " + corners[0] + " corners");
		float[] means = new float[wanted.getAsJsonArray("means").size()];
		for (int i = 0; i < means.length; i++) {
			means[i] = (float) (sum[i] / corners[0]);
		}
		near(wanted.getAsJsonArray("means"), means, cosmetic.id + (pose == null ? "" : " in " + pose.emote().id), 0.02F);
	}

	private static void near(JsonArray wanted, float[] got, String what, float room) {
		for (int i = 0; i < got.length; i++) {
			check(Math.abs(wanted.get(i).getAsFloat() - got[i]) <= room,
				what + ": the launcher says " + wanted + " and the game " + java.util.Arrays.toString(got));
		}
	}

	/** Simple face items remember and clamp their height; full/half-face items and other slots ignore it. */
	private static void faceOffset() {
		try {
			JsonObject saved = JsonParser.parseString(
				"""
					{"face":{"id":"round_glasses","variant":"gold","offset":99}}""").getAsJsonObject();
			Worn glasses = Worn.readAll(saved).getFirst();
			check(glasses.cosmetic().movable() && glasses.offset() == glasses.cosmetic().shift[1],
				"Glasses offset is " + glasses.offset());
			check(glasses.toJson().get("offset").getAsFloat() == glasses.cosmetic().shift[1],
				"Others see " + glasses.toJson());
			for (String id : new String[] {"kitsune_mask", "raven_mask", "half_void"}) {
				JsonObject fixedJson = JsonParser.parseString(
					"""
						{"face":{"id":"%s","variant":"","offset":1.5}}""".formatted(id)).getAsJsonObject();
				Worn fixed = Worn.readAll(fixedJson).getFirst();
				check(!fixed.cosmetic().movable() && fixed.offset() == 0 && !fixed.toJson().has("offset"),
					id + " moved: " + fixed.toJson());
			}
			Worn hat = Worn.readAll(JsonParser.parseString(
				"""
					{"hat":{"id":"crown","variant":"","offset":1.5}}""").getAsJsonObject()).getFirst();
			check(hat.offset() == 0 && !hat.toJson().has("offset"), "A hat moved: " + hat.toJson());
		} catch (IOException e) {
			throw new AssertionError(e);
		}
	}

	/** Starts at the main menu and ends there. */
	public static void fromMenu(ClientGameTestContext context) {
		sameAsLauncher(context);
		oneGlove("left", Bone.LEFT_ARM);
		oneGlove("right", Bone.RIGHT_ARM);
		faceOffset();
		wear(context, EVERYTHING);
		context.runOnClient(client -> ((LumaTitleScreen) client.gui.screen()).showTab(1));
		context.waitTicks(40);
		context.takeScreenshot("wardrobe-menu");
		changeInMenu(context);
	}

	private static void click(ClientGameTestContext context, String id) {
		float[] at = context.computeOnClient(client -> ((LumaTitleScreen) client.gui.screen()).middleOf(id));
		context.getInput().setCursorPos(at[0], at[1]);
		context.waitTicks(3);
		context.getInput().pressMouse(InputConstants.MOUSE_BUTTON_LEFT);
		context.waitTicks(3);
	}

	/** What the file says is worn in a place of the outfit that is on, or null. */
	private static @Nullable JsonObject saved(String slot) {
		try {
			JsonObject json = JsonParser.parseString(Files.readString(file)).getAsJsonObject();
			check(json.getAsJsonArray("outfits").get(0).getAsJsonObject().getAsJsonObject("worn").has("hat"), "The other outfit changed");
			check(json.getAsJsonArray("wheel").size() == Wardrobe.WHEEL_SIZE, "The wheel is gone");
			return json.getAsJsonArray("outfits").get(1).getAsJsonObject().getAsJsonObject("worn").getAsJsonObject(slot);
		} catch (IOException e) {
			throw new AssertionError(e);
		}
	}

	private static boolean wears(String slot, String id, String key, String value) {
		JsonObject item = saved(slot);
		return item != null && item.get("id").getAsString().equals(id) && item.has(key) && item.get(key).getAsString().equals(value);
	}

	private static void showPlace(ClientGameTestContext context, int steps, String picture) {
		for (int i = 0; i < steps; i++) {
			click(context, "clothes place next");
		}
		context.waitTicks(50);
		context.takeScreenshot(picture);
	}

	/** Puts clothes on, recolours them and takes them off in the main menu, and finds that back in the launcher's file. */
	private static void changeInMenu(ClientGameTestContext context) {
		int worn = context.computeOnClient(client -> Wardrobe.choices().size());
		check(worn == EVERYTHING.size(), "Without a list there are " + worn + " things to wear");
		JsonArray ids = new JsonArray();
		context.runOnClient(client -> Catalogue.get().cosmetics.keySet().stream().filter(id -> !id.equals("cap")).forEach(ids::add));
		JsonObject list = new JsonObject();
		list.add("owned", ids);
		Path owned = file.resolveSibling("wardrobe-owned.json");
		try {
			Files.writeString(owned, list.toString());
		} catch (IOException e) {
			throw new AssertionError(e);
		}
		context.runOnClient(client -> LauncherInfo.get().wardrobeOwned = owned.toString());
		context.waitFor(client -> Wardrobe.choices().size() == ids.size(), PATIENT);
		context.waitTicks(60);
		context.takeScreenshot("wardrobe-clothes");
		check(context.computeOnClient(client -> Wardrobe.choices().stream().noneMatch(c -> c.id.equals("cap"))), "Shows what is not owned");

		click(context, "wear crown");
		context.waitFor(client -> saved("hat") != null && saved("hat").get("id").getAsString().equals("crown"), PATIENT);
		click(context, "wear crown");
		context.waitFor(client -> saved("hat") == null, PATIENT);
		check(saved("top") != null, "The rest came off too");
		String last = context.computeOnClient(client -> Catalogue.get().cosmetics.get("top_hat").variants.getLast());
		click(context, "color top_hat " + last);
		context.waitFor(client -> wears("hat", "top_hat", "variant", last), PATIENT);

		context.runOnClient(client -> {
			Cosmetic hat = Catalogue.get().cosmetics.get("top_hat");
			for (int i = 0; i < 20; i++) {
				Wardrobe.takeOff(Slot.HAT);
				Wardrobe.wear(hat, "black");
			}
			check(Wardrobe.wornOn(Slot.HAT).variant().equals("black"), "A change does not show at once");
		});
		context.waitFor(client -> wears("hat", "top_hat", "variant", "black"), PATIENT);
		context.waitTicks(40);
		check(context.computeOnClient(client -> Wardrobe.wornOn(Slot.HAT).variant().equals("black")), "An older change came back");

		showPlace(context, 1 + Slot.GLOVES.ordinal(), "wardrobe-clothes-gloves");
		click(context, "hands");
		context.waitFor(client -> wears("gloves", "boxing_gloves", "hand", "right"), PATIENT);
		showPlace(context, Slot.WINGS.ordinal() - Slot.GLOVES.ordinal(), "wardrobe-clothes-wings");
		click(context, "wear canopy_wings");
		context.waitFor(client -> saved("wings").get("id").getAsString().equals("canopy_wings"), PATIENT);
		context.waitTicks(40);
		context.takeScreenshot("wardrobe-clothes-behind");
		showPlace(context, Slot.PET.ordinal() - Slot.WINGS.ordinal(), "wardrobe-clothes-pets");
		showPlace(context, 1, "wardrobe-clothes-auras");
		click(context, "wardrobe skin");
		context.waitTicks(20);
		context.takeScreenshot("wardrobe-skin");
	}

	private static void look(ClientGameTestContext context, CameraType from, String picture) {
		context.runOnClient(client -> client.options.setCameraType(from));
		context.waitTicks(6);
		context.takeScreenshot(picture);
	}

	public static void inWorld(ClientGameTestContext context, TestSingleplayerContext world) {
		wear(context, EVERYTHING);
		context.waitTicks(20);
		look(context, CameraType.FIRST_PERSON, "wardrobe-arm");
		look(context, CameraType.THIRD_PERSON_FRONT, "wardrobe-front");
		look(context, CameraType.THIRD_PERSON_BACK, "wardrobe-back");
		context.setScreen(() -> new InventoryScreen(Objects.requireNonNull(Minecraft.getInstance().player)));
		context.waitTicks(10);
		context.takeScreenshot("wardrobe-inventory");
		context.runOnClient(client -> client.gui.setScreen(null));

		wear(context, KNIGHT);
		look(context, CameraType.THIRD_PERSON_FRONT, "wardrobe-knight-front");
		look(context, CameraType.THIRD_PERSON_BACK, "wardrobe-knight-back");
		context.getInput().holdKeyFor(InputConstants.KEY_W, 14);
		context.takeScreenshot("wardrobe-knight-walking");
		context.waitTicks(20);
		wear(context, WILD);
		look(context, CameraType.THIRD_PERSON_FRONT, "wardrobe-wild-front");
		context.waitTicks(20);
		context.takeScreenshot("wardrobe-wild-later");
		look(context, CameraType.THIRD_PERSON_BACK, "wardrobe-wild-back");
		wear(context, WILDER);
		look(context, CameraType.THIRD_PERSON_FRONT, "wardrobe-wilder-front");
		wear(context, RAINY);
		look(context, CameraType.THIRD_PERSON_FRONT, "wardrobe-rainy-front");
		look(context, CameraType.THIRD_PERSON_BACK, "wardrobe-rainy-back");
		wear(context, TINKERER);
		look(context, CameraType.THIRD_PERSON_FRONT, "wardrobe-tinkerer-front");
		look(context, CameraType.THIRD_PERSON_BACK, "wardrobe-tinkerer-back");
		wear(context, TRAVELLER);
		look(context, CameraType.THIRD_PERSON_BACK, "wardrobe-traveller-back");

		for (String[] armor : new String[][] {{"head", "iron_helmet"}, {"chest", "iron_chestplate"}, {"feet", "iron_boots"}}) {
			world.getServer().runCommand("item replace entity @a armor." + armor[0] + " with minecraft:" + armor[1]);
		}
		context.waitTicks(10);
		look(context, CameraType.THIRD_PERSON_FRONT, "wardrobe-armor");
		world.getServer().runCommand("item replace entity @a armor.chest with minecraft:elytra");
		context.waitTicks(10);
		look(context, CameraType.THIRD_PERSON_BACK, "wardrobe-elytra");
		play(context, "bow", 1.1);
		context.takeScreenshot("wardrobe-elytra-bow");
		context.runOnClient(client -> Emotes.stop());
		world.getServer().runCommand("clear @a");

		context.runOnClient(client -> ClientConfig.get().cosmetics = false);
		look(context, CameraType.THIRD_PERSON_FRONT, "wardrobe-off");
		context.runOnClient(client -> ClientConfig.get().cosmetics = true);
		wear(context, EVERYTHING);
		look(context, CameraType.FIRST_PERSON, "wardrobe-again");
		OtherPlayersTest.meet(context, EVERYTHING.entrySet().stream()
			.flatMap(worn -> java.util.stream.Stream.of(worn.getKey(), worn.getValue())).toArray(String[]::new));
		wheel(context);
		for (Emote emote : Catalogue.get().emotes.values()) {
			play(context, emote.id, emote.length * 0.4);
			context.takeScreenshot("emote-" + emote.id);
			context.runOnClient(client -> Emotes.stop());
			context.waitTicks(4);
		}
		play(context, "sit", 0.5);
	}

	/** The world was left in the middle of an emote. */
	public static void afterWorld(ClientGameTestContext context) {
		context.setScreen(TitleScreen::new);
		context.waitTicks(20);
		check(context.computeOnClient(client -> Emotes.pose() == null), "The emote goes on in the menu");
	}

	private static void play(ClientGameTestContext context, String id, double until) {
		context.runOnClient(client -> Emotes.play(Catalogue.get().emotes.get(id)));
		context.waitFor(client -> {
			EmotePose pose = Emotes.pose();
			return pose != null && pose.seconds() >= until;
		}, PATIENT);
	}

	/** Opens the wheel with the key, clicks an emote, looks round, and walks away from it. */
	private static void wheel(ClientGameTestContext context) {
		var input = context.getInput();
		input.pressKey(InputConstants.KEY_B);
		context.waitForScreen(EmoteWheel.class);
		context.waitTicks(10);
		float[] fourth = context.computeOnClient(client -> ((EmoteWheel) client.gui.screen()).placeOf(3));
		double scale = context.computeOnClient(client -> (double) client.getWindow().getGuiScale());
		input.setCursorPos(fourth[0] * scale, fourth[1] * scale);
		context.waitTicks(15);
		context.takeScreenshot("emote-wheel");
		input.pressMouse(InputConstants.MOUSE_BUTTON_LEFT);
		context.waitTicks(3);
		check(context.computeOnClient(client -> client.gui.screen() == null), "The wheel stays open");
		check(context.computeOnClient(client -> Emotes.playing() != null && Emotes.playing().id.equals("groove")), "The clicked emote does not play");
		check(context.computeOnClient(client -> client.options.getCameraType() == CameraType.THIRD_PERSON_BACK), "The camera stays inside the player");

		float[] before = context.computeOnClient(client -> new float[] {client.player.getYRot(), Emotes.yaw()});
		context.runOnClient(client -> Emotes.look(200, 0));
		context.waitTicks(3);
		float[] after = context.computeOnClient(client -> new float[] {client.player.getYRot(), Emotes.yaw()});
		check(before[0] == after[0] && Math.abs(after[1] - before[1] - 30) < 0.01, "Looking round turns the player");
		check(context.computeOnClient(client -> Math.abs(client.gameRenderer.mainCamera().yRot() - after[1]) < 0.01), "The camera does not follow the mouse");

		input.holdKeyFor(InputConstants.KEY_W, 3);
		check(context.computeOnClient(client -> Emotes.playing() == null), "The emote goes on while walking");
		check(context.computeOnClient(client -> client.options.getCameraType().isFirstPerson()), "The camera does not come back");

		input.pressKey(InputConstants.KEY_B);
		context.waitForScreen(EmoteWheel.class);
		input.pressKey(InputConstants.KEY_7);
		context.waitTicks(2);
		check(context.computeOnClient(client -> Emotes.playing() != null && Emotes.playing().id.equals("bow")), "Number 7 does not bow");
		context.waitFor(client -> Emotes.playing() == null, PATIENT);
		check(context.computeOnClient(client -> client.options.getCameraType().isFirstPerson()), "The camera does not come back after a bow");

		input.pressKey(InputConstants.KEY_B);
		context.waitForScreen(EmoteWheel.class);
		input.pressKey(InputConstants.KEY_B);
		context.waitTicks(2);
		check(context.computeOnClient(client -> client.gui.screen() == null), "The key does not close the wheel");
	}
}
