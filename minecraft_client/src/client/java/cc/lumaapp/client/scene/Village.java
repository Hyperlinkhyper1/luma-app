package cc.lumaapp.client.scene;

import java.util.Random;
import net.minecraft.core.Direction;
import net.minecraft.util.RandomSource;
import net.minecraft.world.level.block.Block;
import net.minecraft.world.level.block.Blocks;
import net.minecraft.world.level.block.CarvedPumpkinBlock;
import net.minecraft.world.level.block.DoorBlock;
import net.minecraft.world.level.block.DoublePlantBlock;
import net.minecraft.world.level.block.FlowerBedBlock;
import net.minecraft.world.level.block.LanternBlock;
import net.minecraft.world.level.block.LeafLitterBlock;
import net.minecraft.world.level.block.LeavesBlock;
import net.minecraft.world.level.block.SnowLayerBlock;
import net.minecraft.world.level.block.SnowyBlock;
import net.minecraft.world.level.block.StairBlock;
import net.minecraft.world.level.block.state.BlockState;
import net.minecraft.world.level.block.state.properties.DoubleBlockHalf;
import net.minecraft.world.level.block.state.properties.Half;

/**
 * The village behind the main menu, as a small grid of block states, dressed
 * for the season. Only states: the models and textures come from the player's
 * own game.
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
	private static final int[] AUTUMN_LEAVES = {0xE8872B, 0xD2552B, 0xF0B93A, 0xB8402C};
	/** The trees near the path, which change with the season: x, z, height. */
	private static final int[][] NEAR_TREES = {{33, 27, 13}, {52, 24, 15}, {12, 40, 14}, {75, 41, 15}, {8, 53, 13}, {80, 55, 12}};
	/** The trees at the back, which are always spruces. */
	private static final int[][] FAR_TREES = {{30, 17, 12}, {62, 16, 14}, {6, 27, 15}, {81, 27, 14}, {22, 13, 12}, {71, 14, 13}};

	private final Season season;
	private final BlockState[] blocks = new BlockState[WIDTH * HEIGHT * DEPTH];
	private final int[] tints = new int[blocks.length];
	private final boolean[] rooms = new boolean[blocks.length];
	private final Random random = new Random(1912);

	Village(Look look) {
		season = look.season();
		java.util.Arrays.fill(blocks, AIR);
		terrain();
		path();
		pond(29, 41, 6, 4);
		house(17, 25, 11, 10, 6);
		house(58, 27, 12, 11, 6);
		house(38, 14, 9, 8, 5);
		for (int[] tree : FAR_TREES) {
			spruce(tree[0], tree[1], tree[2]);
		}
		for (int i = 0; i < NEAR_TREES.length; i++) {
			nearTree(i);
		}
		for (int[] lamp : new int[][] {{40, 43}, {49, 39}, {40, 32}, {48, 29}, {34, 49}, {55, 47}}) {
			lamp(lamp[0], lamp[1]);
		}
		campfire(53, 43);
		if (season != Season.WINTER) {
			meadow();
		}
		if (season == Season.WINTER || look.weather() == Weather.SNOW) {
			snowfall();
		}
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

	/** The colour of the grass or leaves here, or 0 for the game's own. */
	int tint(int x, int y, int z) {
		return tints[index(x, y, z)];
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

	private void set(int x, int y, int z, BlockState state, int tint) {
		if (inside(x, y, z)) {
			set(x, y, z, state);
			tints[index(x, y, z)] = tint;
		}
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
				if (season == Season.WINTER) {
					set(x, height, z, Blocks.SNOW_BLOCK);
				} else {
					set(x, height, z, Blocks.GRASS_BLOCK.defaultBlockState(), season.grass);
				}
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
					if (season == Season.WINTER) {
						set(x, GROUND - 1, z, random.nextFloat() < 0.75F ? Blocks.PACKED_ICE : Blocks.BLUE_ICE);
					} else {
						set(x, GROUND - 1, z, Blocks.WATER);
						floating(x, z);
					}
				}
			}
		}
	}

	/** Lily pads, or fallen leaves in autumn. */
	private void floating(int x, int z) {
		if (season == Season.AUTUMN) {
			if (random.nextFloat() < 0.35F) {
				litter(x, GROUND, z, 2);
			}
		} else if (random.nextFloat() < 0.14F) {
			set(x, GROUND, z, Blocks.LILY_PAD);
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
		garden(x0, x1, middle, z1 + 1);
	}

	/** What stands against the front of a house, on both sides of the door. */
	private void garden(int x0, int x1, int middle, int z) {
		switch (season) {
			case WINTER -> {
			}
			case SPRING, SUMMER -> {
				Block[] tall = season == Season.SPRING
					? new Block[] {Blocks.LILAC, Blocks.PEONY}
					: new Block[] {Blocks.ROSE_BUSH, Blocks.SUNFLOWER, Blocks.ROSE_BUSH};
				Block[] low = season == Season.SPRING
					? new Block[] {Blocks.PINK_TULIP, Blocks.WHITE_TULIP, Blocks.RED_TULIP}
					: new Block[] {Blocks.OXEYE_DAISY, Blocks.CORNFLOWER, Blocks.POPPY};
				for (int x = x0; x <= x1; x++) {
					int away = Math.abs(x - middle);
					if (away >= 2) {
						set(x, GROUND, z, Blocks.GRASS_BLOCK.defaultBlockState(), season.grass);
						if (away == 2 || random.nextFloat() < 0.55F) {
							set(x, GROUND + 1, z, low[random.nextInt(low.length)]);
						} else {
							tallPlant(x, GROUND + 1, z, tall[random.nextInt(tall.length)]);
						}
					}
				}
			}
			case AUTUMN -> {
				BlockState lit = Blocks.JACK_O_LANTERN.defaultBlockState().setValue(CarvedPumpkinBlock.FACING, Direction.SOUTH);
				set(middle - 2, GROUND + 1, z, lit);
				set(middle + 2, GROUND + 1, z, Blocks.PUMPKIN);
				set(middle + 3, GROUND + 1, z, lit);
				set(x0, GROUND + 1, z, Blocks.HAY_BLOCK);
				set(x0 + 1, GROUND + 1, z, Blocks.HAY_BLOCK);
				set(x0, GROUND + 2, z, Blocks.HAY_BLOCK);
				set(x0 + 1, GROUND + 2, z, Blocks.PUMPKIN);
			}
		}
	}

	private void nearTree(int number) {
		int x = NEAR_TREES[number][0];
		int z = NEAR_TREES[number][1];
		boolean birch = number % 3 == 2;
		switch (season) {
			case WINTER -> spruce(x, z, NEAR_TREES[number][2]);
			case SPRING -> leafy(x, z, 11, Blocks.CHERRY_LOG, Blocks.CHERRY_LEAVES, 0);
			case SUMMER -> leafy(x, z, 12, birch ? Blocks.BIRCH_LOG : Blocks.OAK_LOG, birch ? Blocks.BIRCH_LEAVES : Blocks.OAK_LEAVES,
				birch ? 0x8CC25A : 0x59A83B);
			case AUTUMN -> leafy(x, z, 12, birch ? Blocks.BIRCH_LOG : Blocks.OAK_LOG, birch ? Blocks.BIRCH_LEAVES : Blocks.OAK_LEAVES,
				AUTUMN_LEAVES[number % AUTUMN_LEAVES.length]);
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

	/** A broad tree: one wide crown with smaller ones around it. */
	private void leafy(int x, int z, int height, Block log, Block leaves, int tint) {
		int base = top(x, z) + 1;
		for (int y = 0; y < height - 2; y++) {
			set(x, base + y, z, log);
		}
		crown(x, base + height - 4, z, 4.4, 3.2, leaves, tint);
		double turn = random.nextDouble() * Math.PI;
		for (int i = 0; i < 4; i++) {
			double angle = turn + i * Math.PI / 2;
			int side = (int) Math.round(Math.cos(angle) * 2.9);
			int front = (int) Math.round(Math.sin(angle) * 2.9);
			crown(x + side, base + height - 6 + random.nextInt(3), z + front, 2.9, 2.1, leaves, tint);
		}
	}

	private void crown(int x, int y, int z, double wide, double tall, Block leaves, int tint) {
		int reach = (int) Math.ceil(wide);
		for (int dx = -reach; dx <= reach; dx++) {
			for (int dy = -reach; dy <= reach; dy++) {
				for (int dz = -reach; dz <= reach; dz++) {
					double out = (dx * dx + dz * dz) / (wide * wide) + dy * dy / (tall * tall);
					if ((out < 0.8 || out < 1.05 && random.nextFloat() < 0.6F) && get(x + dx, y + dy, z + dz).isAir()) {
						set(x + dx, y + dy, z + dz, leaves.defaultBlockState(), tint);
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

	/**
	 * Grows what belongs to the season on the grass, thicker in some places than
	 * in others. What is tall stays out of the view on the houses and the player.
	 */
	private void meadow() {
		for (int x = 0; x < WIDTH; x++) {
			for (int z = 0; z < DEPTH; z++) {
				int y = groundAt(x, z);
				if (!get(x, y, z).is(Blocks.GRASS_BLOCK) || !get(x, y + 1, z).isAir()) {
					continue;
				}
				float patch = (float) (Math.sin(x * 0.42 + 0.7) * Math.cos(z * 0.37 - x * 0.09) + 1) / 2;
				boolean open = z < 32 || Math.abs(x - PLAYER_X) > 16;
				if (z > 43 && Math.abs(x - PLAYER_X) < 3) {
					continue;
				}
				switch (season) {
					case WINTER -> {
					}
					case SPRING -> spring(x, y + 1, z, patch);
					case SUMMER -> summer(x, y + 1, z, patch, open);
					case AUTUMN -> autumn(x, y + 1, z, patch, open);
				}
			}
		}
	}

	private void spring(int x, int y, int z, float patch) {
		float luck = random.nextFloat();
		if (random.nextFloat() < underTree(x, z) * 0.8F) {
			set(x, y, z, bed(Blocks.PINK_PETALS), season.grass);
		} else if (luck < 0.16F * patch) {
			Block[] flowers = {Blocks.PINK_TULIP, Blocks.AZURE_BLUET, Blocks.DANDELION, Blocks.ALLIUM, Blocks.WHITE_TULIP};
			set(x, y, z, flowers[Math.floorMod(x / 5 + z / 4 * 3 + random.nextInt(2), flowers.length)]);
		} else if (luck < 0.24F * patch) {
			set(x, y, z, bed(Blocks.WILDFLOWERS), season.grass);
		} else if (luck > 0.84F) {
			set(x, y, z, Blocks.SHORT_GRASS.defaultBlockState(), season.grass);
		}
	}

	private void summer(int x, int y, int z, float patch, boolean open) {
		float luck = random.nextFloat();
		if (luck < 0.14F * patch) {
			Block[] flowers = {Blocks.POPPY, Blocks.CORNFLOWER, Blocks.OXEYE_DAISY, Blocks.DANDELION};
			set(x, y, z, flowers[Math.floorMod(x / 6 + z / 5 * 3 + random.nextInt(2), flowers.length)]);
		} else if (luck < 0.17F && open) {
			tallPlant(x, y, z, Blocks.TALL_GRASS);
		} else if (luck < 0.19F) {
			set(x, y, z, Blocks.FERN.defaultBlockState(), season.grass);
		} else if (luck > 0.94F - 0.2F * patch) {
			set(x, y, z, Blocks.SHORT_GRASS.defaultBlockState(), season.grass);
		}
	}

	private void autumn(int x, int y, int z, float patch, boolean open) {
		float luck = random.nextFloat();
		if (random.nextFloat() < underTree(x, z) * 0.85F) {
			litter(x, y, z, 4);
		} else if (luck < 0.35F * patch) {
			litter(x, y, z, 3);
		} else if (luck > 0.9F) {
			set(x, y, z, Blocks.SHORT_GRASS.defaultBlockState(), season.grass);
		} else if (luck > 0.892F) {
			set(x, y, z, random.nextBoolean() ? Blocks.BROWN_MUSHROOM : Blocks.RED_MUSHROOM);
		} else if (luck > 0.886F && open) {
			set(x, y, z, Blocks.PUMPKIN);
		}
	}

	/** 1 at the trunk of a tree near the path, down to 0 past its crown. */
	private static float underTree(int x, int z) {
		double nearest = Double.MAX_VALUE;
		for (int[] tree : NEAR_TREES) {
			nearest = Math.min(nearest, Math.hypot(x - tree[0], z - tree[1]));
		}
		return (float) Math.clamp((8.5 - nearest) / 4, 0, 1);
	}

	private BlockState bed(Block flowers) {
		return flowers.defaultBlockState()
			.setValue(FlowerBedBlock.FACING, Direction.Plane.HORIZONTAL.getRandomDirection(RandomSource.create(random.nextLong())))
			.setValue(FlowerBedBlock.AMOUNT, 1 + random.nextInt(4));
	}

	private void litter(int x, int y, int z, int most) {
		set(x, y, z, Blocks.LEAF_LITTER.defaultBlockState()
			.setValue(LeafLitterBlock.FACING, Direction.Plane.HORIZONTAL.getRandomDirection(RandomSource.create(random.nextLong())))
			.setValue(LeafLitterBlock.AMOUNT, 1 + random.nextInt(most)), AUTUMN_LEAVES[random.nextInt(AUTUMN_LEAVES.length)]);
	}

	private void tallPlant(int x, int y, int z, Block plant) {
		BlockState state = plant.defaultBlockState();
		set(x, y, z, state.setValue(DoublePlantBlock.HALF, DoubleBlockHalf.LOWER), season.grass);
		set(x, y + 1, z, state.setValue(DoublePlantBlock.HALF, DoubleBlockHalf.UPPER), season.grass);
	}

	/** Lays snow on everything flat that is open to the sky, except the path and the ice. */
	private void snowfall() {
		for (int x = 0; x < WIDTH; x++) {
			for (int z = 0; z < DEPTH; z++) {
				int y = top(x, z);
				BlockState below = get(x, y, z);
				boolean leaves = below.getBlock() instanceof LeavesBlock;
				boolean grass = below.is(Blocks.GRASS_BLOCK);
				boolean ground = grass || below.is(Blocks.SNOW_BLOCK);
				if (!leaves && !below.isSolidRender() || y <= GROUND && !ground) {
					continue;
				}
				if (random.nextFloat() < (leaves || grass ? 0.8F : ground ? 0.3F : 0.9F)) {
					int layers = ground ? 1 : 1 + random.nextInt(2);
					if (grass) {
						set(x, y, z, below.setValue(SnowyBlock.SNOWY, true));
					}
					set(x, y + 1, z, Blocks.SNOW.defaultBlockState().setValue(SnowLayerBlock.LAYERS, layers));
				}
			}
		}
	}
}
