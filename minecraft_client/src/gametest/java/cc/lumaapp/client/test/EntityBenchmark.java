package cc.lumaapp.client.test;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.entity.GpuEntities;
import java.util.Arrays;
import java.util.Locale;
import net.minecraft.client.InactivityFpsLimit;
import net.minecraft.client.Minecraft;
import net.minecraft.client.Screenshot;
import net.minecraft.client.gui.screens.TitleScreen;
import net.minecraft.server.MinecraftServer;
import net.minecraft.world.Difficulty;
import net.minecraft.world.level.GameType;
import net.minecraft.world.level.LevelSettings;
import net.minecraft.world.level.WorldDataConfiguration;
import net.minecraft.world.level.levelgen.WorldOptions;
import net.minecraft.world.level.levelgen.presets.WorldPresets;

/**
 * Measures the frame rate with entities on the graphics card and without, in the same world, turn by turn:
 * {@code ./gradlew :mc26.2:runBenchmark}. A game test can't, because it draws one frame per tick.
 */
public final class EntityBenchmark {
	private static final boolean ON = Boolean.getBoolean("luma.benchmark");
	private static final int[] CROWDS = Arrays.stream(System.getProperty("luma.benchmark.mobs", "0,25,100,300,800").split(","))
		.mapToInt(Integer::parseInt).toArray();
	/** Turns with the graphics card and without, so that a computer warming up counts against both. */
	private static final boolean[] TURNS = {false, true, true, false, false, true, true, false};
	private static final double SETTLE = 0.7;
	private static final double MEASURE = Double.parseDouble(System.getProperty("luma.benchmark.seconds", "1.6"));
	private static final String[] MOBS = {
		"cow", "pig", "sheep", "chicken", "zombie", "skeleton", "creeper", "spider", "villager", "wolf", "enderman", "goat",
		"zombie {equipment:{head:{id:\"iron_helmet\"},chest:{id:\"iron_chestplate\"},legs:{id:\"iron_leggings\"},feet:{id:\"iron_boots\"}}}",
	};

	private static final double[][] frames = new double[2][200_000];
	private static final int[] counts = new int[2];
	private static boolean asked;
	private static int crowd = -1;
	private static int turn;
	private static long since;
	private static long last;
	private static long drawnBefore;

	private EntityBenchmark() {
	}

	public static void frame(Minecraft client) {
		if (!ON) {
			return;
		}
		long now = System.nanoTime();
		if (client.level == null || client.player == null) {
			if (!asked && client.gui.screen() != null && client.gui.overlay() == null) {
				asked = true;
				start(client);
			}
			since = now;
			return;
		}
		double waited = (now - since) / 1e9;
		if (crowd < 0) {
			if (waited > 1 && turn == 0) {
				turn = 1;
				run(client, "gamerule spawn_mobs false", "gamerule advance_time false", "gamerule advance_weather false", "time set noon",
					"execute at @p run tp @p ~ 108 ~ 0 20", "execute at @p run fill ~-26 100 ~4 ~26 100 ~84 grass_block");
			}
			if (waited > 14) {
				run(client, "kill @e[type=!player]");
				next(client, now);
			}
			return;
		}
		boolean gpu = TURNS[turn];
		if (waited > SETTLE) {
			int side = gpu ? 1 : 0;
			frames[side][counts[side]++] = (now - last) / 1e6;
		}
		last = now;
		if (waited < SETTLE + MEASURE) {
			return;
		}
		if (turn == 1 || turn == 3) {
			Screenshot.grab(client.gameDirectory, "crowd-" + CROWDS[crowd] + (gpu ? "-gpu" : "-usual") + ".png",
				client.gameRenderer.mainRenderTarget(), 1, message -> { });
		}
		since = now;
		if (++turn < TURNS.length) {
			ClientConfig.get().gpuEntities = TURNS[turn];
			return;
		}
		report();
		next(client, now);
	}

	private static void start(Minecraft client) {
		var options = client.options;
		options.enableVsync().set(false);
		options.framerateLimit().set(260);
		options.inactivityFpsLimit().set(InactivityFpsLimit.MINIMIZED);
		options.renderDistance().set(12);
		options.pauseOnLostFocus = false;
		client.createWorldOpenFlows().createFreshLevel("benchmark-" + System.currentTimeMillis(),
			new LevelSettings("benchmark", GameType.SPECTATOR, new LevelSettings.DifficultySettings(Difficulty.EASY, false, false), true,
				WorldDataConfiguration.DEFAULT),
			new WorldOptions(20261227L, false, false), WorldPresets::createNormalWorldDimensions, new TitleScreen());
	}

	private static void next(Minecraft client, long now) {
		if (++crowd == CROWDS.length) {
			System.out.println("BENCHMARK done");
			client.stop();
			return;
		}
		turn = 0;
		counts[0] = counts[1] = 0;
		drawnBefore = GpuEntities.drawn;
		ClientConfig.get().gpuEntities = TURNS[0];
		int more = CROWDS[crowd] - (crowd > 0 ? CROWDS[crowd - 1] : 0);
		int from = CROWDS[crowd] - more;
		String[] commands = new String[more];
		for (int i = 0; i < more; i++) {
			int[] spot = spot(from + i);
			String[] mob = MOBS[(from + i) % MOBS.length].split(" ", 2);
			String data = "{NoAI:1b,Silent:1b,PersistenceRequired:1b,Rotation:[" + (from + i) * 47 % 360 + "f,0f]"
				+ (mob.length > 1 ? "," + mob[1].substring(1) : "}");
			commands[i] = "execute at @p run summon " + mob[0] + " ~" + spot[0] + " 101 ~" + spot[1] + " " + data;
		}
		run(client, commands);
		since = now + 1_500_000_000L;
	}

	/** Rows in front of the camera that widen with what it can see. */
	private static int[] spot(int index) {
		int row = 0;
		int wide = 7;
		while (index >= wide) {
			index -= wide;
			row++;
			wide = 7 + row;
		}
		return new int[] {(index - wide / 2) * 2, 10 + row * 2};
	}

	private static void run(Minecraft client, String... commands) {
		MinecraftServer server = client.getSingleplayerServer();
		server.execute(() -> {
			var source = server.createCommandSourceStack().withSuppressedOutput();
			for (String command : commands) {
				server.getCommands().performPrefixedCommand(source, command);
			}
		});
	}

	private static void report() {
		double[] usual = Arrays.copyOf(frames[0], counts[0]);
		double[] gpu = Arrays.copyOf(frames[1], counts[1]);
		double before = 1000 / Arrays.stream(usual).average().orElseThrow();
		double after = 1000 / Arrays.stream(gpu).average().orElseThrow();
		System.out.printf(Locale.ROOT, "BENCHMARK %d mobs: %.0f -> %.0f fps (%+.1f%%), slowest 1%%: %.0f -> %.0f fps, %.0f models a frame on the graphics card%n",
			CROWDS[crowd], before, after, (after / before - 1) * 100, slowest(usual), slowest(gpu),
			(GpuEntities.drawn - drawnBefore) / (double) (counts[1] * (SETTLE + MEASURE) / MEASURE));
	}

	/** The frame rate over the slowest hundredth of all frames. */
	private static double slowest(double[] times) {
		Arrays.sort(times);
		int from = times.length - Math.max(1, times.length / 100);
		return 1000 / Arrays.stream(times, from, times.length).average().orElseThrow();
	}
}
