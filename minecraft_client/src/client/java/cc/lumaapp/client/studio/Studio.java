package cc.lumaapp.client.studio;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.menu.CapturesScreen;
import cc.lumaapp.client.menu.StudioScreen;
import it.unimi.dsi.fastutil.longs.LongSet;
import it.unimi.dsi.fastutil.longs.LongSets;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import java.util.LinkedHashMap;
import java.util.Optional;
import net.minecraft.SharedConstants;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.gui.screens.worldselection.WorldOpenFlows;
import net.minecraft.core.Holder;
import net.minecraft.core.HolderLookup;
import net.minecraft.core.HolderSet;
import net.minecraft.core.registries.Registries;
import net.minecraft.nbt.CompoundTag;
import net.minecraft.nbt.DoubleTag;
import net.minecraft.nbt.FloatTag;
import net.minecraft.nbt.ListTag;
import net.minecraft.nbt.NbtIo;
import net.minecraft.nbt.NbtUtils;
import net.minecraft.resources.Identifier;
import net.minecraft.resources.ResourceKey;
import net.minecraft.server.MinecraftServer;
import net.minecraft.server.level.ServerLevel;
import net.minecraft.world.Difficulty;
import net.minecraft.world.level.ChunkPos;
import net.minecraft.world.level.GameType;
import net.minecraft.world.level.Level;
import net.minecraft.world.level.LevelSettings;
import net.minecraft.world.level.WorldDataConfiguration;
import net.minecraft.world.level.biome.Biomes;
import net.minecraft.world.level.dimension.BuiltinDimensionTypes;
import net.minecraft.world.level.dimension.LevelStem;
import net.minecraft.world.level.levelgen.FlatLevelSource;
import net.minecraft.world.level.levelgen.WorldDimensions;
import net.minecraft.world.level.levelgen.WorldOptions;
import net.minecraft.world.level.levelgen.flat.FlatLevelGeneratorSettings;
import net.minecraft.world.level.storage.LevelResource;
import net.minecraft.world.level.storage.LevelStorageSource;
import org.jspecify.annotations.Nullable;

/**
 * Opens a capture as a world where time stands still and nothing is saved, with the player as an
 * invisible camera. Shader packs and distant terrain work in it as in any other world.
 */
public final class Studio {
	/** The seed of every capture. Nothing is generated from it; it only stands for {@link Capture#biomeSeed}. */
	private static final long SEED = 0x6C756D61L;

	private static volatile @Nullable Capture capture;
	private static volatile LongSet chunks = LongSets.EMPTY_SET;
	private static ShaderChoice.@Nullable Before shadersBefore;
	private static boolean hidHud;
	private static boolean ready;
	private static float fov = 70;

	private Studio() {
	}

	public static @Nullable Capture capture() {
		return capture;
	}

	/** Whether the world on screen is a capture. */
	public static boolean isOpen() {
		return capture != null && Minecraft.getInstance().level != null;
	}

	public static float fov() {
		return fov;
	}

	public static void setFov(float degrees) {
		fov = degrees;
	}

	/** Whether this game can open it: older ones are updated by Minecraft, newer ones can't be read. */
	public static boolean canOpen(Capture wanted) {
		return wanted.dataVersion <= SharedConstants.getCurrentVersion().dataVersion().version();
	}

	public static void open(Capture wanted, Screen parent) {
		Minecraft minecraft = Minecraft.getInstance();
		LevelStorageSource source = LevelStorageSource.createDefault(Capture.root());
		try {
			chunks = LongSets.unmodifiable(wanted.chunks());
			try (var access = source.createAccess(wanted.id())) {
				placePlayer(minecraft, wanted, access.getLevelPath(LevelResource.PLAYER_DATA_DIR));
			}
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.error("Could not open the capture in {}", wanted.folder(), e);
			chunks = LongSets.EMPTY_SET;
			return;
		}
		capture = wanted;
		fov = wanted.fov;
		ready = false;
		shadersBefore = ShaderChoice.remember();
		LevelSettings settings = new LevelSettings(wanted.place, GameType.SPECTATOR,
			new LevelSettings.DifficultySettings(Difficulty.NORMAL, false, false), true, WorldDataConfiguration.DEFAULT);
		new WorldOpenFlows(minecraft, source).createFreshLevel(
			wanted.id(), settings, new WorldOptions(SEED, false, false), registries -> dimensions(registries, wanted), parent);
	}

	private static WorldDimensions dimensions(HolderLookup.Provider registries, Capture wanted) {
		var types = registries.lookupOrThrow(Registries.DIMENSION_TYPE);
		Holder<net.minecraft.world.level.dimension.DimensionType> overworld = types.getOrThrow(BuiltinDimensionTypes.OVERWORLD);
		var biome = registries.lookupOrThrow(Registries.BIOME).getOrThrow(Biomes.THE_VOID);
		FlatLevelGeneratorSettings nothing = new FlatLevelGeneratorSettings(Optional.of(HolderSet.empty()), biome, List.of());
		nothing.updateLayers();
		Holder<net.minecraft.world.level.dimension.DimensionType> type = types
			.get(ResourceKey.create(Registries.DIMENSION_TYPE, Identifier.parse(wanted.dimensionType)))
			.<Holder<net.minecraft.world.level.dimension.DimensionType>>map(found -> found).orElse(overworld);
		Map<ResourceKey<LevelStem>, LevelStem> all = new LinkedHashMap<>();
		all.put(LevelStem.OVERWORLD, new LevelStem(overworld, new FlatLevelSource(nothing)));
		all.put(ResourceKey.create(Registries.LEVEL_STEM, Identifier.parse(wanted.dimension)), new LevelStem(type, new FlatLevelSource(nothing)));
		return new WorldDimensions(all);
	}

	/** The player joins right where the capture was made, so nothing around the world's spawn is loaded first. */
	private static void placePlayer(Minecraft minecraft, Capture wanted, Path folder) throws IOException {
		CompoundTag tag = NbtUtils.addCurrentDataVersion(new CompoundTag());
		ListTag pos = new ListTag();
		pos.add(DoubleTag.valueOf(wanted.x));
		pos.add(DoubleTag.valueOf(wanted.y));
		pos.add(DoubleTag.valueOf(wanted.z));
		tag.put("Pos", pos);
		ListTag rotation = new ListTag();
		rotation.add(FloatTag.valueOf(wanted.yaw));
		rotation.add(FloatTag.valueOf(wanted.pitch));
		tag.put("Rotation", rotation);
		tag.putString("Dimension", wanted.dimension);
		tag.putInt("playerGameType", GameType.SPECTATOR.getId());
		Files.createDirectories(folder);
		NbtIo.writeCompressed(tag, folder.resolve(minecraft.getUser().getProfileId() + ".dat"));
	}

	/** Runs on the server's thread, before the first tick of a world. */
	public static void serverStarted(MinecraftServer server) {
		Capture open = capture;
		if (open == null) {
			return;
		}
		server.tickRateManager().setFrozen(true);
		for (ServerLevel level : server.getAllLevels()) {
			level.noSave = true;
		}
		server.registryAccess().lookup(Registries.WORLD_CLOCK).ifPresent(clocks -> clocks.listElements().forEach(clock -> {
			Long ticks = open.clocks.get(clock.key().identifier().toString());
			if (ticks != null) {
				server.clockManager().setTotalTicks(clock, ticks);
				server.clockManager().setPaused(clock, true);
			}
		}));
	}

	/** Chunks that were not captured stay away: they are empty, and would replace the distant terrain there. */
	public static boolean hides(Level level, ChunkPos pos) {
		Capture open = capture;
		return open != null && (!level.dimension().identifier().toString().equals(open.dimension) || !chunks.contains(pos.pack()));
	}

	/** What the hidden seed of the original world was, for the seed of a capture. */
	public static @Nullable Long biomeSeed(long seed) {
		Capture open = capture;
		return open != null && seed == SEED ? open.biomeSeed : null;
	}

	/** Runs once a frame while a world is on screen. */
	public static void frame(Minecraft minecraft) {
		Capture open = capture;
		if (open == null || minecraft.level == null || minecraft.player == null) {
			return;
		}
		if (!minecraft.gui.hud.isHidden()) {
			minecraft.gui.hud.toggle();
			hidHud = true;
		}
		minecraft.level.setRainLevel(open.rain);
		minecraft.level.setThunderLevel(open.thunder);
		if (!ready && minecraft.gui.screen() == null) {
			ready = true;
			DistantTerrain.onlyRead();
			minecraft.gui.setScreen(new StudioScreen());
		}
	}

	/** Back to the captures in the main menu. */
	public static void leave() {
		Minecraft minecraft = Minecraft.getInstance();
		if (minecraft.level != null) {
			minecraft.level.disconnect(net.minecraft.network.chat.Component.empty());
		}
		minecraft.disconnectWithSavingScreen();
		closed();
		minecraft.gui.setScreen(new CapturesScreen(null));
	}

	/** Puts back what the studio changed; also when the world was left some other way. */
	public static void closed() {
		if (capture == null) {
			return;
		}
		capture = null;
		chunks = LongSets.EMPTY_SET;
		StudioRender.cancel();
		Minecraft minecraft = Minecraft.getInstance();
		if (hidHud && minecraft.gui.hud.isHidden()) {
			minecraft.gui.hud.toggle();
		}
		hidHud = false;
		if (shadersBefore != null) {
			shadersBefore.restore();
			shadersBefore = null;
		}
	}
}
