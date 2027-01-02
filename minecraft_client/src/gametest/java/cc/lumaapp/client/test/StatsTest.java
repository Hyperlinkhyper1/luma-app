package cc.lumaapp.client.test;

import cc.lumaapp.client.data.LauncherInfo;
import cc.lumaapp.client.data.LauncherStats;
import cc.lumaapp.client.data.PlaceStats;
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
import org.apache.commons.io.FileUtils;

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
			expect(4 * 3901, total.centimetres() - without.total().centimetres(), "distance");
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
		Path saves = context.computeOnClient(client -> client.getLevelSource().getBaseDir());
		Path mine = saves.resolve("Luma stats test");
		try {
			world(saves, "Luma stats test", 0, "stats", 369_604);
			String me = context.computeOnClient(client -> client.getUser().getProfileId().toString());
			Files.move(mine.resolve("stats").resolve(PLAYER + ".json"), mine.resolve("stats").resolve(me + ".json"));
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
		try {
			String player = context.computeOnClient(client -> client.getUser().getProfileId().toString());
			world(saves, "luma-test-older", 0, "stats", 120, player, "An older world", 1000);
			world(saves, "luma-test-newer", 0, "players/stats", 345, player, "The world played last", Long.MAX_VALUE / 2);
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
		List<PlaceStats> places = context.computeOnClient(client -> PlaceStats.load()).join();
		if (!places.getFirst().name().equals("The world played last") || places.stream().noneMatch(place -> place.name().equals("An older world"))) {
			throw new AssertionError("The worlds are not in order: " + places.stream().map(PlaceStats::name).toList());
		}
		expect(345 + 67, places.getFirst().stats().mined(), "blocks mined in one world");
		context.runOnClient(client -> LauncherInfo.get().launcher = launcher);
		context.setScreen(LumaTitleScreen::new);
		context.runOnClient(client -> ((LumaTitleScreen) client.gui.screen()).showTab(3));
		context.waitTicks(30);
		context.takeScreenshot("stats-instance");
		scrollStats(context);
		context.takeScreenshot("stats-instance-end");
		LumaClientGameTest.click(context, context.computeOnClient(client -> ((LumaTitleScreen) client.gui.screen()).middleOf("stats all")));
		context.waitTicks(30);
		context.takeScreenshot("stats-all");
		scrollStats(context);
		context.takeScreenshot("stats-all-end");
		LumaClientGameTest.click(context, context.computeOnClient(client -> ((LumaTitleScreen) client.gui.screen()).middleOf("stats more")));
		context.waitTicks(30);
		context.takeScreenshot("stats-expanded");
		for (String section : List.of("items", "mobs")) {
			press(context, "section " + section);
			context.takeScreenshot("stats-expanded-" + section);
			float[] size = context.computeOnClient(client -> new float[] {client.getWindow().getWidth(), client.getWindow().getHeight()});
			context.getInput().setCursorPos(size[0] * 0.33F, size[1] * 0.27F);
			context.waitTicks(10);
			context.takeScreenshot("stats-expanded-" + section + "-pointed");
			press(context, "show empty");
			context.takeScreenshot("stats-expanded-" + section + "-empty");
			context.runOnClient(client -> client.gui.screen().mouseScrolled(0, 0, 0, -9));
			context.waitTicks(20);
			context.takeScreenshot("stats-expanded-" + section + "-empty-scrolled");
			context.runOnClient(client -> client.gui.screen().mouseScrolled(0, 0, 0, -7));
			context.waitTicks(20);
			context.takeScreenshot("stats-expanded-" + section + "-empty-further");
			press(context, "show empty");
		}
		press(context, "stats group next");
		context.takeScreenshot("stats-expanded-by-mod");
		press(context, "stats group back");
		press(context, "section general");
		press(context, "stats scope next");
		context.takeScreenshot("stats-expanded-instance");
		// The world that was played last comes right after this instance.
		press(context, "stats scope next");
		context.takeScreenshot("stats-expanded-world");
		press(context, "stats scope");
		context.takeScreenshot("stats-expanded-scopes");
		press(context, "scope 2");
		LumaClientGameTest.click(context, context.computeOnClient(client -> ((StatsScreen) client.gui.screen()).middleOf("done")));
		context.waitForScreen(LumaTitleScreen.class);
		context.runOnClient(client -> LauncherInfo.get().launcher = before);
		try {
			FileUtils.deleteDirectory(mine.toFile());
			for (String name : List.of("luma-test-older", "luma-test-newer")) {
				FileUtils.deleteDirectory(saves.resolve(name).toFile());
			}
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
	}

	/** What a real server counts is kept while the player is on it, and shown in the menu afterwards. */
	static void onServer(ClientGameTestContext context) {
		try (var server = context.worldBuilder().createServer(); var connection = server.connect()) {
			context.waitTicks(20);
			server.runCommand("give @a minecraft:torch 3");
			context.getInput().holdKeyFor(options -> options.keyJump, 20);
			// luma asks after five seconds and reads the answer three later.
			context.waitTicks(200);
		}
		context.setScreen(LumaTitleScreen::new);
		context.waitTicks(20);
		List<PlaceStats> servers = context.computeOnClient(client -> PlaceStats.load()).join().stream().filter(PlaceStats::server).toList();
		if (servers.stream().noneMatch(place -> place.stats().ticks() > 60 && place.stats().jumps() > 0)) {
			throw new AssertionError("Nothing was kept of the server: " + servers);
		}
		context.runOnClient(client -> ((LumaTitleScreen) client.gui.screen()).showTab(3));
		context.waitTicks(10);
		LumaClientGameTest.click(context, context.computeOnClient(client -> ((LumaTitleScreen) client.gui.screen()).middleOf("stats more")));
		context.waitTicks(30);
		int all = context.computeOnClient(client -> PlaceStats.load()).join().size();
		int together = context.computeOnClient(client -> LauncherInfo.get().launcher == null ? 1 : 2);
		press(context, "stats scope");
		press(context, "scope " + (all + together - 1));
		context.takeScreenshot("stats-expanded-server");
		press(context, "section items");
		context.takeScreenshot("stats-expanded-server-items");
		press(context, "done");
	}

	private static void press(ClientGameTestContext context, String id) {
		LumaClientGameTest.click(context, context.computeOnClient(client -> ((StatsScreen) client.gui.screen()).middleOf(id)));
		context.waitTicks(20);
	}

	private static void scrollStats(ClientGameTestContext context) {
		context.runOnClient(client -> client.gui.screen().mouseScrolled(0, 0, 0, -50));
		context.waitTicks(30);
	}

	private static void world(Path saves, String name, int mode, String place, int mined) throws IOException {
		world(saves, name, mode, place, mined, PLAYER, name, 0);
	}

	private static void world(
		Path saves, String name, int mode, String place, int mined, String player, String title, long played
	) throws IOException {
		Path world = saves.resolve(name);
		Files.createDirectories(world.resolve(place));
		CompoundTag data = new CompoundTag();
		data.putInt("GameType", mode);
		data.putString("LevelName", title);
		data.putLong("LastPlayed", played);
		CompoundTag level = new CompoundTag();
		level.put("Data", data);
		NbtIo.writeCompressed(level, world.resolve("level.dat"));
		String stats = """
			{"stats":{"minecraft:mined":{"minecraft:stone":%d,"minecraft:oak_log":30,"minecraft:grass_block":20,"minecraft:oak_leaves":14,"somemod:odd_ore":3},"minecraft:killed_by":{"minecraft:creeper":3},"minecraft:killed":{"minecraft:zombie":940,"minecraft:pig":31,"minecraft:cow":12,"minecraft:chicken":44,"minecraft:spider":120,"minecraft:ghast":3,"minecraft:slime":60,"minecraft:villager":1,"minecraft:warden":2,"minecraft:ender_dragon":1,"somemod:odd_beast":4,"minecraft:skeleton":611,"minecraft:enderman":77},
			"minecraft:used":{"minecraft:diamond_pickaxe":51234,"minecraft:torch":1204},"minecraft:crafted":{"minecraft:stick":640,"minecraft:chest":12},"minecraft:custom":{
			"minecraft:play_time":9000000,"minecraft:walk_one_cm":2000,"minecraft:swim_one_cm":500,
			"minecraft:fall_one_cm":900,"minecraft:damage_dealt":91234,"minecraft:open_chest":214,"minecraft:sleep_in_bed":31,"minecraft:fish_caught":2,"minecraft:jump":7,"minecraft:sprint_one_cm":1400,"minecraft:aviate_one_cm":1}}}""".formatted(mined);
		Files.writeString(world.resolve(place).resolve(player + ".json"), stats);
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
