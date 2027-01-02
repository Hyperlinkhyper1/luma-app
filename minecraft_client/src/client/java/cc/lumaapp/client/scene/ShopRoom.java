package cc.lumaapp.client.scene;

import net.minecraft.core.Direction;
import net.minecraft.world.item.DyeColor;
import net.minecraft.world.level.block.BarrelBlock;
import net.minecraft.world.level.block.Block;
import net.minecraft.world.level.block.Blocks;
import net.minecraft.world.level.block.LoomBlock;
import net.minecraft.world.level.block.SlabBlock;
import net.minecraft.world.level.block.state.properties.SlabType;

/**
 * A shop from the inside, open on the side of the camera: a stage along the
 * back, stands on both sides, and a rug to walk on in the middle. Nothing high
 * stands in the middle, because the camera looks over it from close by.
 */
public final class ShopRoom extends BlockGrid {
	static final int WIDTH = 19;
	static final int HEIGHT = 9;
	static final int DEPTH = 14;
	static final int GROUND = 1;
	public static final float FLOOR = GROUND + 1;
	public static final float MIDDLE = WIDTH / 2.0F;
	/** Where the player comes in, and goes out again. */
	public static final float DOOR_Z = 12.5F;
	private static final int WALL = 5;
	private static final int STAGE_FROM = 4;
	private static final int STAGE_TO = 14;
	public static final float KEEPER_X = 2.6F;
	public static final float KEEPER_Z = 3.3F;
	/** Where to stand to talk to the shopkeeper. */
	public static final float CHAT_X = 3.8F;
	public static final float CHAT_Z = 4.4F;

	/**
	 * Where the mannequins are: x, y and z, which way they look, and the x and z to look at them from. That is next to them,
	 * because the wings of a mannequin right behind the player look like the player's own.
	 */
	static final float[][] STANDS = {
		{8.2F, FLOOR + 1, 2, 0, 6.9F, 4},
		{10.8F, FLOOR + 1, 2, 0, 9.5F, 4},
		{5.4F, FLOOR + 1, 2, 0, 4.4F, 4},
		{13.6F, FLOOR + 1, 2, 0, 12.3F, 4},
		{2.5F, FLOOR + 0.5F, 5.5F, -55, 4.1F, 5.9F},
		{16.5F, FLOOR + 0.5F, 5.5F, 55, 14.9F, 5.9F},
		{2.5F, FLOOR + 0.5F, 8.5F, -55, 4.1F, 8.9F},
		{16.5F, FLOOR + 0.5F, 8.5F, 55, 14.9F, 8.9F},
	};

	/** What a shop is built of. */
	private record Style(Block floor, Block edge, Block panel, DyeColor wall, DyeColor rug, DyeColor border, Block stage, Block stand) {
	}

	ShopRoom(Shop shop) {
		super(WIDTH, HEIGHT, DEPTH, GROUND);
		Style style = switch (shop) {
			case HATS -> new Style(Blocks.OAK_PLANKS, Blocks.STRIPPED_OAK_LOG, Blocks.SPRUCE_PLANKS, DyeColor.CYAN,
				DyeColor.WHITE, DyeColor.CYAN, Blocks.STRIPPED_OAK_WOOD, Blocks.OAK_SLAB);
			case CLOTHES -> new Style(Blocks.BIRCH_PLANKS, Blocks.STRIPPED_BIRCH_LOG, Blocks.DARK_OAK_PLANKS, DyeColor.PURPLE,
				DyeColor.PINK, DyeColor.WHITE, Blocks.CHERRY_PLANKS, Blocks.CHERRY_SLAB);
			case WONDERS -> new Style(Blocks.DARK_OAK_PLANKS, Blocks.STRIPPED_DARK_OAK_LOG, Blocks.WARPED_PLANKS, DyeColor.BLUE,
				DyeColor.LIGHT_BLUE, DyeColor.YELLOW, Blocks.SMOOTH_QUARTZ, Blocks.SMOOTH_QUARTZ_SLAB);
		};
		floor(style);
		walls(style);
		stage(style);
		furniture(style, shop);
	}

	private void floor(Style style) {
		for (int x = 0; x < WIDTH; x++) {
			for (int z = 0; z < DEPTH - 1; z++) {
				boolean edge = x == 1 || x == WIDTH - 2 || z == DEPTH - 2;
				set(x, GROUND - 1, z, Blocks.DARK_OAK_PLANKS);
				set(x, GROUND, z, edge ? style.edge : style.floor);
			}
		}
		for (int x = 5; x <= 13; x++) {
			for (int z = 4; z <= 9; z++) {
				double dx = (x + 0.5 - MIDDLE) / 4.6;
				double dz = (z - 6.5) / 2.9;
				double out = dx * dx + dz * dz;
				if (out < 1) {
					set(x, GROUND + 1, z, Blocks.CARPET.pick(out < 0.55 ? style.rug : style.border));
				}
			}
		}
		for (int x = 8; x <= 10; x++) {
			set(x, GROUND + 1, DEPTH - 2, Blocks.CARPET.pick(style.border));
		}
	}

	private void walls(Style style) {
		for (int x = 0; x < WIDTH; x++) {
			for (int z = 0; z < DEPTH - 1; z++) {
				boolean side = x == 0 || x == WIDTH - 1;
				if (!side && z != 0) {
					continue;
				}
				boolean post = side && (z == 0 || z == DEPTH - 2 || z == 7) || z == 0 && (x == 3 || x == WIDTH - 4);
				for (int y = 1; y <= WALL + 1; y++) {
					Block block = y == WALL + 1 ? style.edge : post ? Blocks.DARK_OAK_LOG : y <= 1 ? style.panel : Blocks.WOOL.pick(style.wall);
					set(x, GROUND + y, z, block);
				}
			}
		}
		for (int z : new int[] {3, 4, 10}) {
			for (int y = 3; y <= 4; y++) {
				set(0, GROUND + y, z, Blocks.GLASS);
				set(WIDTH - 1, GROUND + y, z, Blocks.GLASS);
			}
		}
	}

	private void stage(Style style) {
		for (int x = STAGE_FROM; x <= STAGE_TO; x++) {
			for (int z = 1; z <= 2; z++) {
				set(x, GROUND + 1, z, style.stage);
			}
		}
		for (int i = 4; i < STANDS.length; i++) {
			set((int) STANDS[i][0], GROUND + 1, (int) STANDS[i][2],
				style.stand.defaultBlockState().setValue(SlabBlock.TYPE, SlabType.BOTTOM));
		}
	}

	private void furniture(Style style, Shop shop) {
		for (int x : new int[] {STAGE_FROM - 1, STAGE_TO + 1}) {
			set(x, GROUND + 1, 1, Blocks.DARK_OAK_FENCE);
			set(x, GROUND + 2, 1, Blocks.DARK_OAK_FENCE);
			set(x, GROUND + 3, 1, Blocks.LANTERN);
		}
		// Rolls of cloth in one corner, the workbench in the other.
		set(1, GROUND + 1, 1, Blocks.WOOL.pick(style.rug));
		set(2, GROUND + 1, 1, Blocks.WOOL.pick(style.border));
		set(1, GROUND + 2, 1, Blocks.WOOL.pick(DyeColor.WHITE));
		set(1, GROUND + 1, 2, Blocks.FLOWERING_AZALEA);
		set(WIDTH - 3, GROUND + 1, 1, Blocks.LOOM.defaultBlockState().setValue(LoomBlock.FACING, Direction.SOUTH));
		set(WIDTH - 2, GROUND + 1, 1, Blocks.BARREL.defaultBlockState().setValue(BarrelBlock.FACING, Direction.UP));
		set(WIDTH - 2, GROUND + 2, 1, Blocks.POTTED_ALLIUM);
		set(WIDTH - 2, GROUND + 1, 2, Blocks.BOOKSHELF);

		// Next to the door: a side table, and a plant across from it.
		set(1, GROUND + 1, 11, Blocks.BARREL.defaultBlockState().setValue(BarrelBlock.FACING, Direction.UP));
		set(1, GROUND + 2, 11, shop == Shop.HATS ? Blocks.POTTED_CORNFLOWER : Blocks.POTTED_PINK_TULIP);
		set(WIDTH - 2, GROUND + 1, 11, Blocks.FLOWERING_AZALEA);
	}

	@Override
	protected boolean taken(int x, int z) {
		return x == (int) KEEPER_X && z == (int) KEEPER_Z;
	}
}
