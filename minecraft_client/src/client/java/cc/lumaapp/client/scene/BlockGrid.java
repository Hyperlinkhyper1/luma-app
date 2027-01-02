package cc.lumaapp.client.scene;

import net.minecraft.core.BlockPos;
import net.minecraft.world.level.EmptyBlockGetter;
import net.minecraft.world.level.block.Block;
import net.minecraft.world.level.block.Blocks;
import net.minecraft.world.level.block.CarpetBlock;
import net.minecraft.world.level.block.DoorBlock;
import net.minecraft.world.level.block.SnowLayerBlock;
import net.minecraft.world.level.block.state.BlockState;

/**
 * A place behind the menu, as a small grid of block states. Only states: the
 * models and textures come from the player's own game.
 */
abstract class BlockGrid {
	protected static final BlockState AIR = Blocks.AIR.defaultBlockState();

	final int width;
	final int height;
	final int depth;
	/** The layer of blocks that people walk on. */
	final int ground;
	protected final BlockState[] blocks;
	protected final int[] tints;
	protected final boolean[] rooms;

	protected BlockGrid(int width, int height, int depth, int ground) {
		this.width = width;
		this.height = height;
		this.depth = depth;
		this.ground = ground;
		blocks = new BlockState[width * height * depth];
		java.util.Arrays.fill(blocks, AIR);
		tints = new int[blocks.length];
		rooms = new boolean[blocks.length];
	}

	final int index(int x, int y, int z) {
		return (y * depth + z) * width + x;
	}

	final boolean inside(int x, int y, int z) {
		return x >= 0 && y >= 0 && z >= 0 && x < width && y < height && z < depth;
	}

	/** Whether this is inside a house, where the lights are on. */
	final boolean isRoom(int x, int y, int z) {
		return rooms[index(x, y, z)];
	}

	/** The colour of the grass or leaves here, or 0 for the game's own. */
	final int tint(int x, int y, int z) {
		return tints[index(x, y, z)];
	}

	final BlockState get(int x, int y, int z) {
		return inside(x, y, z) ? blocks[index(x, y, z)] : AIR;
	}

	protected final void set(int x, int y, int z, BlockState state) {
		if (inside(x, y, z)) {
			blocks[index(x, y, z)] = state;
		}
	}

	protected final void set(int x, int y, int z, Block block) {
		set(x, y, z, block.defaultBlockState());
	}

	protected final void set(int x, int y, int z, BlockState state, int tint) {
		if (inside(x, y, z)) {
			set(x, y, z, state);
			tints[index(x, y, z)] = tint;
		}
	}

	/** Whether someone who is not a block stands here. */
	protected boolean taken(int x, int z) {
		return false;
	}

	/** How high someone's feet are here, or NaN where nobody can walk. Doors count as open. */
	final float standing(int x, int z) {
		BlockState on = get(x, ground + 1, z);
		if (!get(x, ground, z).isSolidRender() || taken(x, z) || blocks(get(x, ground + 2, z))) {
			return Float.NaN;
		}
		if (on.getBlock() instanceof SnowLayerBlock) {
			return ground + 1 + on.getValue(SnowLayerBlock.LAYERS) / 8.0F;
		}
		if (on.getBlock() instanceof CarpetBlock) {
			return ground + 1 + 1 / 16.0F;
		}
		return blocks(on) ? Float.NaN : ground + 1;
	}

	private static boolean blocks(BlockState state) {
		return !(state.getBlock() instanceof DoorBlock)
			&& !state.getCollisionShape(EmptyBlockGetter.INSTANCE, BlockPos.ZERO).isEmpty();
	}
}
