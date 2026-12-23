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
			Motion motion = new Motion(reference.get("seconds").getAsFloat(), reference.get("drape").getAsFloat(), 0);
			for (JsonElement shape : reference.getAsJsonArray("shapes")) {
				checkShape(shape.getAsJsonObject(), motion);
			}
		});
	}

	private static void checkPose(Minecraft client, JsonObject wanted) {
		var model = new PlayerModel(client.getModelManager().entityModels().get().bakeLayer(ModelLayers.PLAYER), false);
		Emote emote = Catalogue.get().emotes.get(wanted.get("emote").getAsString());
		new EmotePose(emote, wanted.get("seconds").getAsDouble(), wanted.get("weight").getAsFloat()).apply(model);
		for (Map.Entry<String, JsonElement> point : wanted.getAsJsonObject("points").entrySet()) {
			Bone bone = Bone.of(point.getKey());
			PoseStack stack = new PoseStack();
			model.root().translateAndRotate(stack);
			ModelPart part = bone.in(model);
			if (bone != Bone.ROOT) {
				// The game's legs sit a tenth of a pixel further in than the launcher's.
				part.x += bone.originX - part.getInitialPose().x();
				part.y += 24 - bone.originY - part.getInitialPose().y();
				part.translateAndRotate(stack);
			}
			Vector3f at = stack.last().pose().transformPosition(
				new Vector3f(3 - bone.originX, bone.originY - 15, -2).div(16));
			near(point.getValue().getAsJsonArray(), new float[] {at.x * 16, 24 - at.y * 16, -at.z * 16},
				emote.id + " " + wanted.get("seconds") + " " + bone, 0.02F);
		}
	}

	private static void checkShape(JsonObject wanted, Motion motion) {
		Cosmetic cosmetic = Catalogue.get().cosmetics.get(wanted.get("cosmetic").getAsString());
		double[] sum = new double[8];
		int[] corners = {0};
		for (Cosmetic.Part part : cosmetic.parts) {
			VertexConsumer adding = (VertexConsumer) Proxy.newProxyInstance(
				WardrobeTest.class.getClassLoader(), new Class<?>[] {VertexConsumer.class}, (proxy, method, given) -> {
					check(given.length == 11, "Unexpected " + method);
					int weight = 1 + corners[0]++ % 13;
					float[] corner = {
						(float) given[0] * 16 + part.bone.originX, part.bone.originY - (float) given[1] * 16, -(float) given[2] * 16,
						(float) given[8], -(float) given[9], -(float) given[10], (float) given[4], (float) given[5]
					};
					for (int i = 0; i < corner.length; i++) {
						sum[i] += corner[i] * weight;
					}
					return null;
				});
			part.draw(new PoseStack().last(), adding, new int[] {1, 1}, wanted.get("slim").getAsBoolean(), motion, 0, 0);
		}
		check(corners[0] == wanted.get("corners").getAsInt(), cosmetic.id + " has " + corners[0] + " corners");
		float[] means = new float[sum.length];
		for (int i = 0; i < sum.length; i++) {
			means[i] = (float) (sum[i] / corners[0]);
		}
		near(wanted.getAsJsonArray("means"), means, cosmetic.id, 0.02F);
	}

	private static void near(JsonArray wanted, float[] got, String what, float room) {
		for (int i = 0; i < got.length; i++) {
			check(Math.abs(wanted.get(i).getAsFloat() - got[i]) <= room,
				what + ": the launcher says " + wanted + " and the game " + java.util.Arrays.toString(got));
		}
	}

	/** Starts at the main menu and ends there. */
	public static void fromMenu(ClientGameTestContext context) {
		sameAsLauncher(context);
		wear(context, EVERYTHING);
		context.runOnClient(client -> ((LumaTitleScreen) client.gui.screen()).showTab(1));
		context.waitTicks(40);
		context.takeScreenshot("wardrobe-menu");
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
