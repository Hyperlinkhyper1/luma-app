package cc.lumaapp.client.test;

import cc.lumaapp.client.menu.CapturesScreen;
import cc.lumaapp.client.menu.LumaTitleScreen;
import cc.lumaapp.client.menu.StudioScreen;
import cc.lumaapp.client.studio.Capture;
import cc.lumaapp.client.studio.Capturer;
import cc.lumaapp.client.studio.RenderSize;
import cc.lumaapp.client.studio.ShaderChoice;
import cc.lumaapp.client.studio.Studio;
import cc.lumaapp.client.studio.StudioRender;
import com.mojang.blaze3d.platform.InputConstants;
import com.mojang.blaze3d.platform.NativeImage;
import java.io.DataInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.RandomAccessFile;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;
import net.fabricmc.fabric.api.client.gametest.v1.context.TestServerContext;
import net.fabricmc.loader.api.FabricLoader;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.gui.screens.TitleScreen;
import net.minecraft.core.registries.BuiltInRegistries;
import net.minecraft.world.level.block.Block;
import net.minecraft.world.level.chunk.LevelChunk;
import net.minecraft.world.level.chunk.LevelChunkSection;
import net.minecraft.world.level.chunk.status.ChunkStatus;

/** Captures a world, opens it again from the main menu, compares the two and renders it at several sizes. */
final class StudioTest {
	private static final int RADIUS = 5;
	/** How far two renders of the same view may differ, out of 255 a pixel. */
	private static final double SAME = 4;

	private static final boolean DISTANT = FabricLoader.getInstance().isModLoaded("voxy") || FabricLoader.getInstance().isModLoaded("distanthorizons");

	private record Seen(Map<String, Integer> blocks, Map<String, Integer> entities, long time, float rain, List<Integer> window) {
	}

	private StudioTest() {
	}

	static void run(ClientGameTestContext context) {
		Seen before;
		shaderPacks();
		try (var world = context.worldBuilder().create()) {
			var server = world.getServer();
			context.waitFor(client -> client.level != null && client.levelRenderer.hasRenderedAllSections(), 1200);
			if (DISTANT) {
				farTower(context, server);
			}
			for (String command : List.of(
				"time set 11500", DISTANT ? "weather clear" : "weather rain", "gamemode creative @a", "effect clear @a", "tp @s ~ ~2 ~ 180 12",
				"fill ~6 ~ ~-8 ~12 ~6 ~-8 minecraft:oak_planks", "fill ~7 ~1 ~-8 ~11 ~5 ~-8 minecraft:glass",
				"fill ~-8 ~-1 ~-14 ~-2 ~-1 ~-8 minecraft:water", "setblock ~3 ~ ~-6 minecraft:chest", "setblock ~2 ~ ~-6 minecraft:sea_lantern",
				"summon minecraft:cow ~-3 ~ ~-5 {NoAI:1b}", "summon minecraft:armor_stand ~4 ~ ~-4", "summon minecraft:sheep ~0 ~ ~-7 {NoAI:1b,Color:14b}")) {
				server.runCommand("execute as @p at @s run " + command);
			}
			context.waitTicks(140);
			context.takeScreenshot("studio-world");
			before = context.computeOnClient(StudioTest::look);
			context.getInput().pressKey(InputConstants.KEY_F9);
			context.waitFor(client -> Capturer.busy(), 40);
			context.takeScreenshot("studio-capturing");
			context.waitFor(client -> !Capturer.busy(), 1200);
			context.waitTicks(10);
			context.takeScreenshot("studio-captured");
		}
		context.waitForScreen(LumaTitleScreen.class);
		context.waitTicks(10);
		click(context, "captures");
		context.waitForScreen(CapturesScreen.class);
		context.waitTicks(30);
		context.takeScreenshot("studio-captures");
		Capture capture = Capture.all().getFirst();
		check(capture.lods == (DISTANT ? Capture.Lods.SAVED : Capture.Lods.NONE), "Distant terrain is " + capture.lods);
		check(Files.isRegularFile(capture.picture()), "The capture has no picture");

		click(context, "capture " + capture.id());
		context.waitForScreen(StudioScreen.class);
		context.waitTicks(80);
		context.takeScreenshot("studio-panel");
		Seen after = context.computeOnClient(StudioTest::look);
		check(before.blocks.equals(after.blocks), "Other blocks: " + difference(before.blocks, after.blocks));
		Map<String, Integer> expected = new TreeMap<>(before.entities);
		expected.merge("minecraft:mannequin", 1, Integer::sum);
		check(expected.equals(after.entities), "Other entities: " + difference(expected, after.entities));
		check(Math.abs(before.time - after.time) < 40, "It was " + before.time + " and is " + after.time);
		check(DISTANT || after.rain > 0.9F, "The rain stopped: " + after.rain);
		context.runOnClient(client -> {
			check(client.player.isSpectator(), "The player is no camera");
			check(client.level.tickRateManager().isFrozen(), "Time goes on");
			check(client.gui.hud.isHidden(), "The HUD shows");
		});

		List<Integer> window = window(context);
		render(context, RenderSize.FULL_HD, 1, false, "render-plain");
		if (ShaderChoice.available() && ShaderChoice.all().size() > 0) {
			String pack = ShaderChoice.all().getFirst();
			context.runOnClient(client -> check(ShaderChoice.use(pack), pack + " does not work"));
			context.waitTicks(60);
			context.takeScreenshot("studio-shaders");
			render(context, RenderSize.ULTRA_HD, 2, true, "render-shaders-4k-2");
			render(context, RenderSize.SIXTEEN_K, 3, true, "render-shaders-16k");
		} else {
			Path once = render(context, RenderSize.ULTRA_HD, 1, false, "render-4k-1");
			Path twice = render(context, RenderSize.ULTRA_HD, 2, false, "render-4k-2");
			Path thrice = render(context, RenderSize.ULTRA_HD, 3, false, "render-4k-3");
			compare(once, twice);
			compare(once, thrice);
			click(context, "render", RenderSize.SIXTEEN_K);
			context.waitFor(client -> StudioRender.running(), 100);
			context.waitTicks(3);
			context.takeScreenshot("studio-drawing");
			keep(context, RenderSize.SIXTEEN_K, "render-16k");
		}
		check(window.equals(window(context)), "The window went from " + window + " to " + window(context));
		context.waitTicks(5);
		context.takeScreenshot("studio-after");

		click(context, "fly");
		context.waitTicks(10);
		context.runOnClient(client -> check(client.gui.screen() == null, "Flying shows " + client.gui.screen()));
		context.takeScreenshot("studio-flying");
		context.getInput().pressKey(InputConstants.KEY_ESCAPE);
		context.waitForScreen(StudioScreen.class);
		context.waitTicks(3);
		click(context, "leave");
		context.waitForScreen(CapturesScreen.class);
		context.waitTicks(20);
		context.runOnClient(client -> {
			check(!Studio.isOpen() && Studio.capture() == null, "The studio is still open");
			check(!client.gui.hud.isHidden(), "The HUD stayed hidden");
		});
		check(Capture.all().size() == 1, "The capture is gone after looking at it");
		click(context, "delete " + capture.id());
		context.waitTicks(3);
		click(context, "answer yes");
		context.waitTicks(20);
		check(Capture.all().isEmpty() && !Files.exists(capture.folder()), "The capture was not deleted");
		context.setScreen(TitleScreen::new);
		context.waitTicks(5);
	}

	/** Copies the packs of {@code -Pshaders=<folder>} to the game, which starts without any. */
	private static void shaderPacks() {
		String from = System.getProperty("luma.test.shaders", "");
		if (from.isEmpty()) {
			return;
		}
		try (var packs = Files.newDirectoryStream(Path.of(from), "*.zip")) {
			Path to = Files.createDirectories(FabricLoader.getInstance().getGameDir().resolve("shaderpacks"));
			for (Path pack : packs) {
				Files.copy(pack, to.resolve(pack.getFileName()), StandardCopyOption.REPLACE_EXISTING);
			}
		} catch (IOException e) {
			throw new AssertionError(e);
		}
	}

	/** A tower outside the loaded chunks, so whoever sees it sees the distant terrain. */
	private static void farTower(ClientGameTestContext context, TestServerContext server) {
		server.runCommand("execute as @p at @s run tp @s ~ ~ ~-176");
		context.waitTicks(100);
		server.runCommand("execute as @p at @s run fill ~-6 ~ ~-6 ~6 ~50 ~6 minecraft:red_concrete");
		server.runCommand("execute as @p at @s run tp @s ~ ~ ~40");
		context.waitTicks(200);
		server.runCommand("execute as @p at @s run tp @s ~ ~ ~136");
		context.waitTicks(300);
	}

	/** What is around the player: how often each block, and who. */
	private static Seen look(Minecraft client) {
		Map<String, Integer> blocks = new TreeMap<>();
		int middleX = client.player.chunkPosition().x();
		int middleZ = client.player.chunkPosition().z();
		for (int x = middleX - RADIUS; x <= middleX + RADIUS; x++) {
			for (int z = middleZ - RADIUS; z <= middleZ + RADIUS; z++) {
				LevelChunk chunk = client.level.getChunkSource().getChunk(x, z, ChunkStatus.FULL, false);
				if (chunk == null) {
					blocks.merge("no chunk", 1, Integer::sum);
					continue;
				}
				int hash = 1;
				for (LevelChunkSection section : chunk.getSections()) {
					for (int i = 0; i < 4096; i++) {
						hash = hash * 31 + Block.getId(section.getBlockState(i & 15, i >> 8, i >> 4 & 15));
					}
				}
				blocks.put(x + " " + z, hash);
				blocks.merge("block entities", chunk.getBlockEntities().size(), Integer::sum);
			}
		}
		Map<String, Integer> entities = new TreeMap<>();
		client.level.entitiesForRendering().forEach(entity -> {
			if (entity != client.player) {
				entities.merge(BuiltInRegistries.ENTITY_TYPE.getKey(entity.getType()).toString(), 1, Integer::sum);
			}
		});
		var clocks = client.level.registryAccess().lookupOrThrow(net.minecraft.core.registries.Registries.WORLD_CLOCK);
		long time = cc.lumaapp.client.mc.WorldFormat.time(client.level, clocks.getOrThrow(net.minecraft.world.clock.WorldClocks.OVERWORLD));
		return new Seen(blocks, entities, time, client.level.getRainLevel(1), List.of());
	}

	private static String difference(Map<String, Integer> one, Map<String, Integer> other) {
		List<String> found = new ArrayList<>();
		one.forEach((key, value) -> {
			if (!value.equals(other.get(key))) {
				found.add(key + ": " + value + " became " + other.get(key));
			}
		});
		other.forEach((key, value) -> {
			if (!one.containsKey(key)) {
				found.add(key + ": " + value + " is new");
			}
		});
		return String.join(", ", found);
	}

	private static Path render(ClientGameTestContext context, RenderSize size, int grid, boolean shaders, String name) {
		context.runOnClient(client -> check(StudioRender.start(size, grid, shaders), "The render did not start"));
		return keep(context, size, name);
	}

	private static Path keep(ClientGameTestContext context, RenderSize size, String name) {
		context.waitFor(client -> StudioRender.current().stage() == StudioRender.Stage.DONE
			|| StudioRender.current().stage() == StudioRender.Stage.FAILED, 6000);
		StudioRender done = context.computeOnClient(client -> StudioRender.current());
		check(done.stage() == StudioRender.Stage.DONE, name + " failed");
		try {
			try (DataInputStream in = new DataInputStream(Files.newInputStream(done.file()))) {
				in.skipNBytes(16);
				int width = in.readInt();
				int height = in.readInt();
				check(width == size.width && height == size.height, size + " became " + width + " x " + height);
			}
			try (RandomAccessFile end = new RandomAccessFile(done.file().toFile(), "r")) {
				byte[] last = new byte[4];
				end.seek(end.length() - 8);
				end.readFully(last);
				check(new String(last, StandardCharsets.US_ASCII).equals("IEND"), "The picture has no end");
			}
			check(!Files.exists(done.file().resolveSibling(done.file().getFileName() + ".part")), "The raw picture was left behind");
			Path kept = FabricLoader.getInstance().getGameDir().resolve(name + ".png");
			Files.move(done.file(), kept, StandardCopyOption.REPLACE_EXISTING);
			return kept;
		} catch (IOException e) {
			throw new AssertionError(e);
		}
	}

	/** Woven the wrong way round, a picture has the same colours but a comb over every edge. */
	private static void compare(Path one, Path other) {
		try (InputStream first = Files.newInputStream(one); InputStream second = Files.newInputStream(other);
			NativeImage a = NativeImage.read(first); NativeImage b = NativeImage.read(second)) {
			long apart = 0;
			long roughA = 0;
			long roughB = 0;
			long count = 0;
			for (int y = 0; y < a.getHeight(); y += 3) {
				for (int x = 0; x < a.getWidth() - 1; x++) {
					apart += distance(a.getPixel(x, y), b.getPixel(x, y));
					roughA += distance(a.getPixel(x, y), a.getPixel(x + 1, y));
					roughB += distance(b.getPixel(x, y), b.getPixel(x + 1, y));
					count++;
				}
			}
			double average = apart / (double) count;
			double rougher = roughB / (double) roughA;
			System.out.printf("STUDIO %s: %.3f apart, %.3f times as rough%n", other.getFileName(), average, rougher);
			check(average < SAME, other.getFileName() + " differs by " + average);
			check(rougher < 1.15, other.getFileName() + " is " + rougher + " times as rough");
		} catch (IOException e) {
			throw new AssertionError(e);
		}
	}

	private static int distance(int one, int other) {
		return (Math.abs((one >> 16 & 255) - (other >> 16 & 255)) + Math.abs((one >> 8 & 255) - (other >> 8 & 255))
			+ Math.abs((one & 255) - (other & 255))) / 3;
	}

	private static List<Integer> window(ClientGameTestContext context) {
		return context.computeOnClient(client -> List.of(client.getWindow().getWidth(), client.getWindow().getHeight(),
			client.getWindow().getGuiScale(), client.gameRenderer.mainRenderTarget().width));
	}

	private static void click(ClientGameTestContext context, String id, RenderSize size) {
		context.runOnClient(client -> StudioScreen.choose(size));
		context.waitTicks(3);
		click(context, id);
	}

	private static void click(ClientGameTestContext context, String id) {
		LumaClientGameTest.click(context, context.computeOnClient(client -> middle(client.gui.screen(), id)));
		context.waitTicks(3);
	}

	private static float[] middle(Screen screen, String id) {
		return switch (screen) {
			case StudioScreen studio -> studio.middleOf(id);
			case CapturesScreen captures -> captures.middleOf(id);
			case LumaTitleScreen title -> title.middleOf(id);
			default -> throw new AssertionError(screen + " is open");
		};
	}

	private static void check(boolean holds, String message) {
		if (!holds) {
			throw new AssertionError(message);
		}
	}
}
