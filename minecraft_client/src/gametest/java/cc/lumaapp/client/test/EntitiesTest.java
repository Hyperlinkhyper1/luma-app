package cc.lumaapp.client.test;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.entity.GpuEntities;
import cc.lumaapp.client.hud.HudModule;
import com.mojang.blaze3d.platform.NativeImage;
import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;
import net.fabricmc.fabric.api.client.gametest.v1.context.TestSingleplayerContext;

/** Entities drawn by the graphics card look like the ones Minecraft draws. */
final class EntitiesTest {
	private static final String ARMOR = "equipment:{head:{id:\"%1$s_helmet\"},chest:{id:\"%1$s_chestplate\"},legs:{id:\"%1$s_leggings\"},feet:{id:\"%1$s_boots\"}}";
	/** Models with layers, parts that are hidden or stretched, small ones, and ones that partly stay with Minecraft. */
	private static final String[] MOBS = {
		"cow", "sheep {Color:14b}", "sheep {Sheared:1b}", "pig", "chicken", "cow {Age:-24000}", "villager", "horse {Variant:770,Tame:1b}",
		"zombie {" + ARMOR.formatted("iron") + "}", "skeleton", "creeper", "spider", "enderman", "wolf {Owner:\"Luma\"}", "slime {Size:1}", "shulker",
		"armor_stand {ShowArms:1b}", "iron_golem", "piglin {IsImmuneToZombification:1b}", "donkey {ChestedHorse:1b}", "fox", "bat {BatFlags:1b}", "ghast",
		"zombie {active_effects:[{id:\"glowing\",duration:-1}]}", "llama {DecorItem:{id:\"red_carpet\"}}", "axolotl", "bee", "cat", "turtle", "warden",
	};
	/** A colour may be a rounding apart. */
	private static final int SAME = 12;
	private static final double MOST_DIFFERENT = 0.001;

	private EntitiesTest() {
	}

	static void inWorld(ClientGameTestContext context, TestSingleplayerContext world) {
		var server = world.getServer();
		server.runCommand("gamerule spawn_mobs false");
		server.runCommand("time set noon");
		server.runCommand("tp @a 0.5 -52 -4.5 0 30");
		server.runCommand("gamemode spectator @a");
		for (int i = 0; i < MOBS.length; i++) {
			String[] mob = MOBS[i].split(" ", 2);
			server.runCommand("summon " + mob[0] + " " + ((i % 6) * 3 - 7) + " -60 " + (i / 6 * 4 + 3) + " {NoAI:1b,Silent:1b,PersistenceRequired:1b,Rotation:["
				+ (150 + i * 13 % 60) + "f,0f]" + (mob.length > 1 ? "," + mob[1].substring(1) : "}"));
		}
		context.runOnClient(client -> {
			for (HudModule module : HudModule.values()) {
				module.placement().on = false;
			}
		});
		context.waitTicks(60);
		server.runCommand("tick freeze");
		context.waitTicks(20);

		boolean before = ClientConfig.get().gpuEntities;
		Path usual = picture(context, "entities-usual", false);
		long drawn = GpuEntities.drawn;
		Path gpu = picture(context, "entities-gpu", true);
		if (GpuEntities.drawn == drawn) {
			throw new AssertionError("No model was drawn by the graphics card");
		}
		Path again = picture(context, "entities-usual-again", false);
		double noise = different(usual, again);
		double change = different(usual, gpu);
		System.out.printf("Entities: %.4f%% of the picture differs, and %.4f%% between two the usual way%n", change * 100, noise * 100);
		if (change > noise + MOST_DIFFERENT) {
			throw new AssertionError("Entities look different when the graphics card draws them: " + change);
		}

		server.runCommand("kill @e[type=!player]");
		String glinting = ARMOR.replace("\"}", "\",components:{enchantments:{unbreaking:1}}}").formatted("diamond");
		for (int i = 0; i < 14; i++) {
			server.runCommand("summon zombie " + (i * 2 - 13) + " -60 " + (3 + i % 2 * 3) + " {NoAI:1b,Silent:1b,Rotation:[180f,0f]"
				+ (i % 3 == 0 ? "," + glinting : "") + "}");
		}
		context.waitTicks(20);
		picture(context, "entities-glint", true);
		ClientConfig.get().gpuEntities = before;
		server.runCommand("tick unfreeze");
	}

	private static Path picture(ClientGameTestContext context, String name, boolean gpu) {
		context.runOnClient(client -> ClientConfig.get().gpuEntities = gpu);
		context.waitTicks(6);
		return context.takeScreenshot(name);
	}

	/** The share of the picture that differs, below the sky. */
	private static double different(Path one, Path other) {
		try (InputStream first = Files.newInputStream(one); InputStream second = Files.newInputStream(other);
			NativeImage a = NativeImage.read(first); NativeImage b = NativeImage.read(second)) {
			int from = a.getHeight() / 5;
			long count = 0;
			for (int y = from; y < a.getHeight(); y++) {
				for (int x = 0; x < a.getWidth(); x++) {
					int p = a.getPixel(x, y);
					int q = b.getPixel(x, y);
					if (Math.abs((p >> 16 & 255) - (q >> 16 & 255)) > SAME || Math.abs((p >> 8 & 255) - (q >> 8 & 255)) > SAME
						|| Math.abs((p & 255) - (q & 255)) > SAME) {
						count++;
					}
				}
			}
			return count / (double) ((a.getHeight() - from) * (long) a.getWidth());
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
	}
}
