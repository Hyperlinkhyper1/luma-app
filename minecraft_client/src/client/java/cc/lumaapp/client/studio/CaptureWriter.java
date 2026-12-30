package cc.lumaapp.client.studio;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.mc.WorldFormat;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonArray;
import com.mojang.serialization.JsonOps;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.EnumMap;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CompletableFuture;
import java.util.stream.Stream;
import net.minecraft.SharedConstants;
import net.minecraft.client.multiplayer.ClientLevel;
import net.minecraft.client.player.AbstractClientPlayer;
import net.minecraft.core.Registry;
import net.minecraft.core.SectionPos;
import net.minecraft.core.registries.Registries;
import net.minecraft.nbt.CompoundTag;
import net.minecraft.nbt.ListTag;
import net.minecraft.nbt.NbtUtils;
import net.minecraft.resources.Identifier;
import net.minecraft.resources.RegistryDataLoader;
import net.minecraft.resources.RegistryOps;
import net.minecraft.server.packs.PackType;
import net.minecraft.util.ProblemReporter;
import net.minecraft.util.datafix.DataFixTypes;
import net.minecraft.util.datafix.DataFixers;
import net.minecraft.world.entity.Entity;
import net.minecraft.world.entity.EntitySpawnReason;
import net.minecraft.world.entity.EntityTypes;
import net.minecraft.world.entity.EquipmentSlot;
import net.minecraft.world.entity.Pose;
import net.minecraft.world.entity.decoration.Mannequin;
import net.minecraft.world.entity.player.Player;
import net.minecraft.world.entity.player.PlayerModelPart;
import net.minecraft.world.item.component.ResolvableProfile;
import net.minecraft.world.level.ChunkPos;
import net.minecraft.world.level.LightLayer;
import net.minecraft.world.level.block.entity.BlockEntity;
import net.minecraft.world.level.chunk.DataLayer;
import net.minecraft.world.level.chunk.LevelChunk;
import net.minecraft.world.level.chunk.LevelChunkSection;
import net.minecraft.world.level.chunk.storage.RegionStorageInfo;
import net.minecraft.world.level.chunk.storage.SerializableChunkData;
import net.minecraft.world.level.chunk.storage.SimpleRegionStorage;
import net.minecraft.world.level.levelgen.Heightmap;
import net.minecraft.world.level.storage.LevelStorageSource;
import net.minecraft.world.level.storage.TagValueOutput;
import org.jspecify.annotations.Nullable;

/** Writes a capture the way Minecraft saves a world, so the game itself can open it. */
final class CaptureWriter implements AutoCloseable {
	private static final List<Pose> MANNEQUIN_POSES = List.of(Pose.STANDING, Pose.CROUCHING, Pose.SWIMMING, Pose.FALL_FLYING, Pose.SLEEPING);

	private final Path dimensionFolder;
	private final SimpleRegionStorage chunks;
	private final SimpleRegionStorage entities;
	private final List<CompletableFuture<Void>> writes = new ArrayList<>();

	CaptureWriter(Path folder, ClientLevel level) throws IOException {
		try (var access = LevelStorageSource.createDefault(folder.getParent()).createAccess(String.valueOf(folder.getFileName()))) {
			dimensionFolder = access.getDimensionPath(level.dimension());
		}
		String name = String.valueOf(folder.getFileName());
		chunks = new SimpleRegionStorage(new RegionStorageInfo(name, level.dimension(), "chunk"),
			dimensionFolder.resolve("region"), DataFixers.getDataFixer(), false, DataFixTypes.CHUNK);
		entities = new SimpleRegionStorage(new RegionStorageInfo(name, level.dimension(), "entities"),
			dimensionFolder.resolve("entities"), DataFixers.getDataFixer(), false, DataFixTypes.ENTITY_CHUNK);
		registries(level, folder.resolve("datapacks").resolve("luma"));
	}

	Path dimensionFolder() {
		return dimensionFolder;
	}

	/** Copies a chunk with its light. Only on the game's own thread. */
	static SerializableChunkData copy(ClientLevel level, LevelChunk chunk) {
		ChunkPos pos = chunk.getPos();
		var light = level.getLightEngine();
		LevelChunkSection[] sections = chunk.getSections();
		List<SerializableChunkData.SectionData> data = new ArrayList<>();
		for (int y = light.getMinLightSection(); y < light.getMaxLightSection(); y++) {
			int index = chunk.getSectionIndexFromSectionY(y);
			LevelChunkSection section = index >= 0 && index < sections.length ? sections[index].copy() : null;
			DataLayer blocks = copy(light.getLayerListener(LightLayer.BLOCK).getDataLayerData(SectionPos.of(pos, y)));
			DataLayer sky = copy(light.getLayerListener(LightLayer.SKY).getDataLayerData(SectionPos.of(pos, y)));
			if (section != null || blocks != null || sky != null) {
				data.add(new SerializableChunkData.SectionData(y, section, blocks, sky));
			}
		}
		Map<Heightmap.Types, long[]> heights = new EnumMap<>(Heightmap.Types.class);
		chunk.getHeightmaps().forEach(each -> heights.put(each.getKey(), each.getValue().getRawData().clone()));
		List<CompoundTag> blockEntities = new ArrayList<>();
		for (BlockEntity each : List.copyOf(chunk.getBlockEntities().values())) {
			try {
				blockEntities.add(each.saveWithFullMetadata(level.registryAccess()));
			} catch (RuntimeException e) {
				LumaClient.LOGGER.debug("Left {} out of the capture", each, e);
			}
		}
		return WorldFormat.chunk(level, chunk, heights, data, blockEntities);
	}

	private static @Nullable DataLayer copy(@Nullable DataLayer light) {
		return light == null || light.isEmpty() ? null : light.copy();
	}

	void chunk(SerializableChunkData data) {
		writes.add(chunks.write(data.chunkPos(), data.write()));
		if (writes.size() >= 64) {
			waitForWrites();
		}
	}

	private void waitForWrites() {
		writes.forEach(CompletableFuture::join);
		writes.clear();
	}

	/** Everything that stands around at this moment. Players become mannequins with their skin and gear. */
	void entities(ClientLevel level) {
		Map<ChunkPos, ListTag> byChunk = new HashMap<>();
		for (Entity entity : level.entitiesForRendering()) {
			try {
				CompoundTag tag = entity instanceof AbstractClientPlayer player ? mannequin(level, player) : save(level, entity);
				if (tag != null) {
					byChunk.computeIfAbsent(entity.chunkPosition(), pos -> new ListTag()).add(tag);
				}
			} catch (RuntimeException e) {
				LumaClient.LOGGER.debug("Left {} out of the capture", entity, e);
			}
		}
		byChunk.forEach((pos, list) -> {
			CompoundTag tag = NbtUtils.addCurrentDataVersion(new CompoundTag());
			tag.putIntArray("Position", new int[] {pos.x(), pos.z()});
			tag.put("Entities", list);
			writes.add(entities.write(pos, tag));
		});
	}

	private static @Nullable CompoundTag save(ClientLevel level, Entity entity) {
		// Whoever rides something is saved with it, except on a player, who is not saved as one.
		if (entity.getVehicle() instanceof Player) {
			return null;
		}
		TagValueOutput out = TagValueOutput.createWithContext(ProblemReporter.DISCARDING, level.registryAccess());
		return entity.save(out) ? out.buildResult() : null;
	}

	private static @Nullable CompoundTag mannequin(ClientLevel level, AbstractClientPlayer player) {
		if (player.isSpectator() || player.isInvisible()) {
			return null;
		}
		Mannequin stand = EntityTypes.MANNEQUIN.create(level, EntitySpawnReason.LOAD);
		if (stand == null) {
			return null;
		}
		stand.snapTo(player.getX(), player.getY(), player.getZ(), player.getYHeadRot(), player.getXRot());
		for (EquipmentSlot slot : EquipmentSlot.VALUES) {
			if (slot.getType() != EquipmentSlot.Type.ANIMAL_ARMOR && slot.getType() != EquipmentSlot.Type.SADDLE) {
				stand.setItemSlot(slot, player.getItemBySlot(slot).copy());
			}
		}
		TagValueOutput out = TagValueOutput.createWithContext(ProblemReporter.DISCARDING, level.registryAccess());
		if (!stand.save(out)) {
			return null;
		}
		Pose pose = MANNEQUIN_POSES.contains(player.getPose()) ? player.getPose() : Pose.STANDING;
		out.store("pose", Mannequin.POSE_CODEC, pose);
		out.store("profile", ResolvableProfile.CODEC, ResolvableProfile.createResolved(player.getGameProfile()));
		out.store("hidden_layers", PlayerModelPart.CODEC.listOf(),
			Stream.of(PlayerModelPart.values()).filter(part -> !player.isModelPartShown(part)).toList());
		out.putBoolean("immovable", true);
		out.putBoolean("NoGravity", true);
		out.putBoolean("hide_description", true);
		return out.buildResult();
	}

	/**
	 * Biomes, dimensions and such that came from the server or from a data pack of the world are not in the
	 * game, so they go along as a data pack.
	 */
	private static void registries(ClientLevel level, Path pack) throws IOException {
		int written = 0;
		for (RegistryDataLoader.RegistryData<?> each : RegistryDataLoader.WORLD_REGISTRIES) {
			written += registry(level, each, pack);
		}
		if (written == 0) {
			return;
		}
		var version = SharedConstants.getCurrentVersion().packVersion(PackType.SERVER_DATA);
		JsonArray format = new JsonArray();
		format.add(version.major());
		format.add(version.minor());
		JsonObject about = new JsonObject();
		about.addProperty("description", "What this capture needs from the world it was made in");
		about.add("min_format", format);
		about.add("max_format", format);
		JsonObject meta = new JsonObject();
		meta.add("pack", about);
		Files.writeString(pack.resolve("pack.mcmeta"), meta.toString());
	}

	private static <T> int registry(ClientLevel level, RegistryDataLoader.RegistryData<T> kind, Path pack) throws IOException {
		Registry<T> registry = level.registryAccess().lookup(kind.key()).orElse(null);
		if (registry == null) {
			return 0;
		}
		RegistryOps<JsonElement> ops = RegistryOps.create(JsonOps.INSTANCE, level.registryAccess());
		int written = 0;
		for (var element : registry.listElements().toList()) {
			if (registry.registrationInfo(element.key()).flatMap(info -> info.knownPackInfo()).isPresent()) {
				continue;
			}
			Identifier id = element.key().identifier();
			var json = kind.elementCodec().encodeStart(ops, element.value());
			if (json.result().isEmpty()) {
				LumaClient.LOGGER.warn("Left {} out of the capture: {}", element.key(), json.error().map(error -> error.message()).orElse(""));
				continue;
			}
			Path folder = pack.resolve("data").resolve(id.getNamespace()).resolve(Registries.elementsDirPath(kind.key()));
			Path file = folder.resolve(id.getPath() + ".json").normalize();
			// The name comes from the server.
			if (!file.startsWith(folder)) {
				continue;
			}
			Files.createDirectories(file.getParent());
			Files.writeString(file, json.result().get().toString());
			written++;
		}
		return written;
	}

	void finish() {
		waitForWrites();
		chunks.synchronize(true).join();
		entities.synchronize(true).join();
	}

	@Override
	public void close() throws IOException {
		try (entities) {
			chunks.close();
		}
	}
}
