package cc.lumaapp.client.mc;

import it.unimi.dsi.fastutil.shorts.ShortList;
import java.util.List;
import java.util.Map;
import net.minecraft.client.multiplayer.ClientLevel;
import net.minecraft.core.Holder;
import net.minecraft.nbt.CompoundTag;
import net.minecraft.world.clock.WorldClock;
import net.minecraft.world.level.chunk.ChunkAccess;
import net.minecraft.world.level.chunk.LevelChunk;
import net.minecraft.world.level.chunk.UpgradeData;
import net.minecraft.world.level.chunk.status.ChunkStatus;
import net.minecraft.world.level.chunk.storage.SerializableChunkData;
import net.minecraft.world.level.levelgen.Heightmap;

/** What this version writes down for a chunk. */
public final class WorldFormat {
	private WorldFormat() {
	}

	/** A finished chunk in which nothing is planned to happen. */
	public static SerializableChunkData chunk(
		ClientLevel level, LevelChunk chunk, Map<Heightmap.Types, long[]> heights,
		List<SerializableChunkData.SectionData> sections, List<CompoundTag> blockEntities
	) {
		return new SerializableChunkData(level.palettedContainerFactory(), chunk.getPos(), chunk.getMinSectionY(), level.getGameTime(), 0,
			ChunkStatus.FULL, null, null, UpgradeData.EMPTY, heights, new ChunkAccess.PackedTicks(List.of(), List.of()),
			new ShortList[0], true, sections, null, List.of(), blockEntities, new CompoundTag());
	}

	public static long time(ClientLevel level, Holder<WorldClock> clock) {
		return level.clockManager().getInstance(clock).totalTicks();
	}
}
