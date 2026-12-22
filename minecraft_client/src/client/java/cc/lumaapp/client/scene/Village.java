package cc.lumaapp.client.scene;

import java.util.Random;
import net.minecraft.core.Direction;
import net.minecraft.world.level.block.Block;
import net.minecraft.world.level.block.Blocks;
import net.minecraft.world.level.block.DoorBlock;
import net.minecraft.world.level.block.LanternBlock;
import net.minecraft.world.level.block.SnowLayerBlock;
import net.minecraft.world.level.block.StairBlock;
import net.minecraft.world.level.block.state.BlockState;
import net.minecraft.world.level.block.state.properties.DoubleBlockHalf;
import net.minecraft.world.level.block.state.properties.Half;

/**
 * The snowy village behind the main menu, as a small grid of block states.
 * Only states: the models and textures come from the player's own game.
 * The camera looks from the south, down the path in the middle.
 */
final class Village {
	static final int WIDTH = 88;
	static final int HEIGHT = 40;
	static final int DEPTH = 72;
	static final int GROUND = 7;
	static final float PLAYER_X = 44.5F;
	static final float PLAYER_Z = 47.5F;

	private static final BlockState AIR = Blocks.AIR.defaultBlockState();
	private final BlockState[] blocks = new BlockState[WIDTH * HEIGHT * DEPTH];
	private final boolean[] rooms = new boolean[blocks.length];
	private final Random random = new Random(1912);

	Village() {
		java.util.Arrays.fill(blocks, AIR);
		terrain();
		path();
		pond(29, 41, 6, 4);
		house(17, 25, 11, 10, 6);
		house(58, 27, 12, 11, 6);
		house(38, 14, 9, 8, 5);
		spruce(33, 27, 13);
		spruce(52, 24, 15);
		spruce(12, 40, 14);
		spruce(75, 41, 15);
		spruce(30, 17, 12);
		spruce(62, 16, 14);
		spruce(6, 27, 15);
		spruce(81, 27, 14);
		spruce(22, 13, 12);
		spruce(71, 14, 13);
		spruce(8, 53, 13);
		spruce(80, 55, 12);
		for (int[] lamp : new int[][] {{40, 43}, {49, 39}, {40, 32}, {48, 29}, {34, 49}, {55, 47}}) {
			lamp(lamp[0], lamp[1]);
		}
		campfire(53, 43);
		snowfall();
	}

	static int index(int x, int y, int z) {
		return (y * DEPTH + z) * WIDTH + x;
	}

	static boolean inside(int x, int y, int z) {
		return x >= 0 && y >= 0 && z >= 0 && x < WIDTH && y < HEIGHT && z < DEPTH;
	}

	/** Whether this is inside a house, where the lights are on. */
	boolean isRoom(int x, int y, int z) {
		return rooms[index(x, y, z)];
	}

	BlockState get(int x, int y, int z) {
		return inside(x, y, z) ? blocks[index(x, y, z)] : AIR;
	}

	private void set(int x, int y, int z, BlockState state) {
		if (inside(x, y, z)) {
			blocks[index(x, y, z)] = state;
		}
	}

	private void set(int x, int y, int z, Block block) {
		set(x, y, z, block.defaultBlockState());
	}

	private int top(int x, int z) {
		for (int y = HEIGHT - 1; y > 0; y--) {
			if (!get(x, y, z).isAir()) {
				return y;
			}
		}
		return 0;
	}

	private int groundAt(int x, int z) {
		double back = Math.max(0, (15 - z) / 15.0);
		double side = Math.max(0, (Math.abs(x - WIDTH / 2.0) - 32) / 12.0);
		double roll = Math.sin(x * 0.21 + 1.3) * 1.2 + Math.cos(z * 0.27 + x * 0.11) * 1.1;
		double hills = back * back * 13 + side * side * 6;
		return GROUND + (int) Math.round(hills + roll * Math.min(1, back * 2 + side * 1.5));
	}

	private void terrain() {
		for (int x = 0; x < WIDTH; x++) {
			for (int z = 0; z < DEPTH; z++) {
				int height = groundAt(x, z);
				for (int y = 0; y < height; y++) {
					set(x, y, z, y < height - 3 ? Blocks.STONE : Blocks.DIRT);
				}
				set(x, height, z, Blocks.SNOW_BLOCK);
			}
		}
	}

	private static double pathCentre(int z) {
		return 44 + Math.sin(z * 0.16) * 1.6;
	}

	private void path() {
		Block[] stones = {
			Blocks.STONE_BRICKS, Blocks.COBBLESTONE, Blocks.CRACKED_STONE_BRICKS, Blocks.ANDESITE, Blocks.GRAVEL, Blocks.STONE_BRICKS
		};
		for (int z = 22; z < DEPTH; z++) {
			for (int x = 38; x <= 50; x++) {
				double away = Math.abs(x + 0.5 - pathCentre(z));
				if (away < 1.6 || away < 2.7 && random.nextFloat() < 0.6F) {
					set(x, GROUND, z, stones[random.nextInt(stones.length)]);
				}
			}
		}
		for (int x = 28; x < 60; x++) {
			for (int z = 36; z <= 37; z++) {
				if (random.nextFloat() < 0.8F) {
					set(x, GROUND, z, stones[random.nextInt(stones.length)]);
				}
			}
		}
	}

	private void pond(int centreX, int centreZ, int radiusX, int radiusZ) {
		for (int x = centreX - radiusX; x <= centreX + radiusX; x++) {
			for (int z = centreZ - radiusZ; z <= centreZ + radiusZ; z++) {
				double dx = (x - centreX) / (double) radiusX;
				double dz = (z - centreZ) / (double) radiusZ;
				if (dx * dx + dz * dz < 0.95) {
					set(x, GROUND, z, AIR);
					set(x, GROUND - 1, z, random.nextFloat() < 0.75F ? Blocks.PACKED_ICE : Blocks.BLUE_ICE);
				}
			}
		}
	}

	private void house(int x0, int z0, int width, int depth, int wall) {
		int x1 = x0 + width - 1;
		int z1 = z0 + depth - 1;
		int middle = (x0 + x1) / 2;
		for (int x = x0; x <= x1; x++) {
			for (int z = z0; z <= z1; z++) {
				set(x, GROUND, z, Blocks.COBBLESTONE);
				boolean edge = x == x0 || x == x1 || z == z0 || z == z1;
				boolean corner = (x == x0 || x == x1) && (z == z0 || z == z1);
				for (int y = 1; y <= wall; y++) {
					Block block = corner ? Blocks.SPRUCE_LOG : y == 1 ? Blocks.STONE_BRICKS : Blocks.SPRUCE_PLANKS;
					set(x, GROUND + y, z, edge ? block.defaultBlockState() : AIR);
					rooms[index(x, GROUND + y, z)] = !edge;
				}
			}
		}
		int[] windowsX = {x0 + 2, x1 - 3};
		for (int windowX : windowsX) {
			for (int y = 2; y <= 3; y++) {
				set(windowX, GROUND + y, z1, Blocks.GLASS);
				set(windowX + 1, GROUND + y, z1, Blocks.GLASS);
			}
		}
		for (int z = z0 + 2; z < z1 - 2; z += 4) {
			for (int y = 2; y <= 3; y++) {
				for (int x : new int[] {x0, x1}) {
					set(x, GROUND + y, z, Blocks.GLASS);
					set(x, GROUND + y, z + 1, Blocks.GLASS);
				}
			}
		}
		BlockState door = Blocks.SPRUCE_DOOR.defaultBlockState().setValue(DoorBlock.FACING, Direction.SOUTH);
		set(middle, GROUND + 1, z1, door.setValue(DoorBlock.HALF, DoubleBlockHalf.LOWER));
		set(middle, GROUND + 2, z1, door.setValue(DoorBlock.HALF, DoubleBlockHalf.UPPER));
		BlockState hanging = Blocks.LANTERN.defaultBlockState().setValue(LanternBlock.HANGING, true);
		set(x0 + 3, GROUND + wall, z1 - 2, hanging);
		set(x1 - 3, GROUND + wall, z1 - 2, hanging);
		set(middle, GROUND + wall, z0 + 2, hanging);

		BlockState roof = Blocks.DARK_OAK_STAIRS.defaultBlockState().setValue(StairBlock.HALF, Half.BOTTOM);
		int half = (width + 1) / 2;
		for (int step = -1; step < half; step++) {
			int y = GROUND + wall + 1 + step;
			int left = x0 + step;
			int right = x1 - step;
			for (int z = z0 - 1; z <= z1 + 1; z++) {
				if (left == right) {
					set(left, y, z, Blocks.DARK_OAK_PLANKS);
				} else if (left < right) {
					set(left, y, z, roof.setValue(StairBlock.FACING, Direction.EAST));
					set(right, y, z, roof.setValue(StairBlock.FACING, Direction.WEST));
				}
			}
			for (int x = left + 1; x < right; x++) {
				if (step >= 0) {
					set(x, y, z0, Blocks.STRIPPED_SPRUCE_WOOD);
					set(x, y, z1, Blocks.STRIPPED_SPRUCE_WOOD);
				}
			}
		}
		set(middle, GROUND + wall + 2, z1, Blocks.GLASS);
		set(middle, GROUND + wall + 2, z1 - 2, Blocks.LANTERN);
		set(middle, GROUND + wall + 1, z1 - 2, Blocks.SPRUCE_PLANKS);
		set(middle - 2, GROUND + 4, z1 + 1, hanging);
		set(middle + 2, GROUND + 4, z1 + 1, hanging);
		for (int side : new int[] {middle - 2, middle + 2}) {
			for (int y = 5; y <= wall; y++) {
				set(side, GROUND + y, z1 + 1, Blocks.SPRUCE_FENCE);
			}
		}
		for (int y = wall; y < wall + half + 2; y++) {
			set(x1 - 2, GROUND + y, z0 + 2, Blocks.BRICKS);
		}
	}

	private void spruce(int x, int z, int height) {
		int base = top(x, z) + 1;
		for (int y = 0; y < height; y++) {
			set(x, base + y, z, Blocks.SPRUCE_LOG);
		}
		for (int y = 3; y <= height + 1; y++) {
			double taper = (height + 1.5 - y) / height;
			double radius = Math.max(0.6, taper * 4.6 * (y % 2 == 0 ? 1 : 0.68));
			int reach = (int) Math.ceil(radius);
			for (int dx = -reach; dx <= reach; dx++) {
				for (int dz = -reach; dz <= reach; dz++) {
					if (dx * dx + dz * dz <= radius * radius && get(x + dx, base + y, z + dz).isAir()) {
						set(x + dx, base + y, z + dz, Blocks.SPRUCE_LEAVES);
					}
				}
			}
		}
	}

	private void lamp(int x, int z) {
		set(x, GROUND, z, Blocks.STONE_BRICKS);
		set(x, GROUND + 1, z, Blocks.STONE_BRICK_WALL);
		set(x, GROUND + 2, z, Blocks.SPRUCE_FENCE);
		set(x, GROUND + 3, z, Blocks.SPRUCE_FENCE);
		set(x, GROUND + 4, z, Blocks.LANTERN);
	}

	private void campfire(int x, int z) {
		for (int dx = -1; dx <= 1; dx++) {
			for (int dz = -1; dz <= 1; dz++) {
				set(x + dx, GROUND, z + dz, random.nextBoolean() ? Blocks.COARSE_DIRT : Blocks.GRAVEL);
			}
		}
		set(x, GROUND + 1, z, Blocks.CAMPFIRE);
		BlockState log = Blocks.STRIPPED_SPRUCE_LOG.defaultBlockState()
			.setValue(net.minecraft.world.level.block.RotatedPillarBlock.AXIS, Direction.Axis.X);
		for (int dx = -1; dx <= 1; dx++) {
			set(x + dx, GROUND + 1, z - 3, log);
		}
		set(x + 3, GROUND + 1, z, Blocks.SPRUCE_LOG);
	}

	/** Lays snow on everything flat that is open to the sky, except the path and the ice. */
	private void snowfall() {
		for (int x = 0; x < WIDTH; x++) {
			for (int z = 0; z < DEPTH; z++) {
				int y = top(x, z);
				BlockState below = get(x, y, z);
				boolean leaves = below.is(Blocks.SPRUCE_LEAVES);
				boolean ground = below.is(Blocks.SNOW_BLOCK);
				if (!leaves && !below.isSolidRender() || y <= GROUND && !ground) {
					continue;
				}
				if (random.nextFloat() < (leaves ? 0.8F : ground ? 0.3F : 0.9F)) {
					int layers = ground ? 1 : 1 + random.nextInt(2);
					set(x, y + 1, z, Blocks.SNOW.defaultBlockState().setValue(SnowLayerBlock.LAYERS, layers));
				}
			}
		}
	}
}
