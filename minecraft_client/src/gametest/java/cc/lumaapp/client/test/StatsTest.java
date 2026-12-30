package cc.lumaapp.client.test;

import cc.lumaapp.client.data.LauncherInfo;
import cc.lumaapp.client.data.LauncherStats;
import cc.lumaapp.client.data.WorldStats;
import cc.lumaapp.client.menu.LumaTitleScreen;
import cc.lumaapp.client.menu.StatsScreen;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;
import net.minecraft.nbt.CompoundTag;
import net.minecraft.nbt.NbtIo;

/** The stats of all instances together, on worlds made up for it. */
final class StatsTest {
	private static final String PLAYER = "a0581111-2222-3333-4444-555566667777";
	private static final String FRIEND = "b0581111-2222-3333-4444-555566667777";

	static void fromMenu(ClientGameTestContext context) {
		LauncherInfo.Everything before = LauncherInfo.get().launcher;
		LauncherInfo.Everything launcher = new LauncherInfo.Everything();
		launcher.playTimeSeconds = 1_234_567;
		launcher.launches = 412;
		launcher.instances = 3;
		launcher.players = List.of(PLAYER.replace("-", ""));
		int[] own = new int[2];
		try {
			Path folder = Files.createTempDirectory("luma-stats");
			Path first = folder.resolve("one/saves");
			Path second = folder.resolve("two/saves");
			world(first, "Survival", 0, "stats", 4_000_000);
			world(first, "Creative", 1, "players/stats", 70);
			// A copy of a survival server, whose world is set to creative.
			world(second, "Server", 1, "stats", 70_000);
			world(second, "Adventure", 2, "players/stats", 200);
			Files.createDirectories(second.resolve("Not a world"));
			// The second folder twice, as for two instances linked to it.
			launcher.saves = List.of(first.toString(), second.toString(), second + "/../saves", folder.resolve("gone").toString());
			LauncherInfo.Everything none = new LauncherInfo.Everything();
			LauncherStats without = context.computeOnClient(client -> LauncherStats.load(none)).join();
			own[0] = without.survival().worlds();
			own[1] = without.creative().worlds();
			LauncherStats all = context.computeOnClient(client -> LauncherStats.load(launcher)).join();
			expect(3, all.survival().worlds() - own[0], "survival worlds");
			expect(1, all.creative().worlds() - own[1], "creative worlds");
			expect(4_070_401, all.survival().mined() - without.survival().mined(), "blocks mined in survival");
			expect(137, all.creative().mined() - without.creative().mined(), "blocks mined in creative");
			WorldStats total = all.total();
			expect(4_070_538, total.mined() - without.total().mined(), "blocks mined");
			expect(8, total.fish() - without.total().fish(), "fish");
			expect(4_070_270, count(total, "minecraft:mined", "minecraft:stone") - count(without.total(), "minecraft:mined", "minecraft:stone"), "stone");
			expect(12, count(total, "minecraft:killed_by", "minecraft:creeper") - count(without.total(), "minecraft:killed_by", "minecraft:creeper"), "creepers");
			expect(4 * 2500, total.centimetres() - without.total().centimetres(), "distance");
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
		context.runOnClient(client -> LauncherInfo.get().launcher = launcher);
		context.setScreen(LumaTitleScreen::new);
		context.runOnClient(client -> ((LumaTitleScreen) client.gui.screen()).showTab(3));
		context.waitTicks(30);
		context.takeScreenshot("stats-instance");
		LumaClientGameTest.click(context, context.computeOnClient(client -> ((LumaTitleScreen) client.gui.screen()).middleOf("stats all")));
		context.waitTicks(30);
		context.takeScreenshot("stats-all");
		LumaClientGameTest.click(context, context.computeOnClient(client -> ((LumaTitleScreen) client.gui.screen()).middleOf("stats more")));
		context.waitTicks(30);
		context.takeScreenshot("stats-expanded");
		for (String section : List.of("distance", "mined", "crafted", "killed_by")) {
			LumaClientGameTest.click(context, context.computeOnClient(client -> ((StatsScreen) client.gui.screen()).middleOf("section " + section)));
			context.waitTicks(20);
			context.takeScreenshot("stats-expanded-" + section);
		}
		LumaClientGameTest.click(context, context.computeOnClient(client -> ((StatsScreen) client.gui.screen()).middleOf("stats scope next")));
		context.waitTicks(20);
		context.takeScreenshot("stats-expanded-instance");
		LumaClientGameTest.click(context, context.computeOnClient(client -> ((StatsScreen) client.gui.screen()).middleOf("done")));
		context.waitForScreen(LumaTitleScreen.class);
		context.runOnClient(client -> LauncherInfo.get().launcher = before);
	}

	private static void world(Path saves, String name, int mode, String place, int mined) throws IOException {
		Path world = saves.resolve(name);
		Files.createDirectories(world.resolve(place));
		CompoundTag data = new CompoundTag();
		data.putInt("GameType", mode);
		CompoundTag level = new CompoundTag();
		level.put("Data", data);
		NbtIo.writeCompressed(level, world.resolve("level.dat"));
		String stats = """
			{"stats":{"minecraft:mined":{"minecraft:stone":%d,"minecraft:oak_log":64,"somemod:odd_ore":3},"minecraft:killed_by":{"minecraft:creeper":3},"minecraft:custom":{
			"minecraft:play_time":9000000,"minecraft:walk_one_cm":2000,"minecraft:swim_one_cm":500,
			"minecraft:fall_one_cm":900,"minecraft:fish_caught":2,"minecraft:jump":7}}}""".formatted(mined);
		Files.writeString(world.resolve(place).resolve(PLAYER + ".json"), stats);
		Files.writeString(world.resolve(place).resolve(FRIEND + ".json"), stats);
	}

	private static long count(WorldStats stats, String kind, String id) {
		return stats.of(kind).getOrDefault(id, 0L);
	}

	private static void expect(long wanted, long got, String what) {
		if (wanted != got) {
			throw new AssertionError("Expected " + wanted + " for " + what + ", got " + got);
		}
	}
}
