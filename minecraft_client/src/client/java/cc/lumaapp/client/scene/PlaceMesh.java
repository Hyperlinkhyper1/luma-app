package cc.lumaapp.client.scene;

import com.mojang.blaze3d.vertex.BufferBuilder;
import com.mojang.blaze3d.vertex.ByteBufferBuilder;
import com.mojang.blaze3d.vertex.DefaultVertexFormat;
import com.mojang.blaze3d.vertex.MeshData;
import com.mojang.renderpearl.api.pipeline.PrimitiveTopology;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.List;
import net.minecraft.client.Minecraft;
import net.minecraft.client.color.block.BlockColors;
import net.minecraft.client.color.block.BlockTintSource;
import net.minecraft.client.model.geom.builders.UVPair;
import net.minecraft.client.renderer.block.BlockStateModelSet;
import net.minecraft.client.renderer.block.dispatch.BlockStateModelPart;
import net.minecraft.client.renderer.texture.TextureAtlasSprite;
import net.minecraft.client.resources.model.geometry.BakedQuad;
import net.minecraft.core.BlockPos;
import net.minecraft.core.Direction;
import net.minecraft.util.RandomSource;
import net.minecraft.world.level.block.Blocks;
import net.minecraft.world.level.block.CarvedPumpkinBlock;
import net.minecraft.world.level.block.DoorBlock;
import net.minecraft.world.level.block.VegetationBlock;
import net.minecraft.world.level.block.state.BlockState;
import net.minecraft.world.level.block.state.properties.DoubleBlockHalf;
import org.joml.Vector3f;
import org.joml.Vector3fc;

/**
 * Turns a place into one mesh with the light baked in: lantern light that
 * floods from block to block, moonlight with shadows, and darker corners. The
 * doors come last, each with its own range, because they open.
 */
final class PlaceMesh {
	private static final Vector3f MOON = new Vector3f(-0.52F, 0.74F, 0.42F).normalize();
	private static final float[] LAMP_LIGHT = {1.28F, 0.78F, 0.34F};
	private static final int SAMPLES = 4;
	private static final float WATER_LEVEL = 8 / 9.0F;

	private final Place place;
	private final BlockGrid grid;
	private final boolean[] solid;
	private final boolean[] shades;
	private final byte[] light;
	private final int[] roofs;
	private final float[] rgb = new float[3];
	private int vertices;

	/** A door, by its lower half, and which indices draw it. */
	record Door(int x, int y, int z, int first, int count) {
	}

	/** The finished vertices, the memory they live in, the doors among them, and where people can walk. */
	record Built(ByteBufferBuilder memory, MeshData mesh, List<Door> doors, Ground ground) implements AutoCloseable {
		@Override
		public void close() {
			mesh.close();
			memory.close();
		}
	}

	private PlaceMesh(Place place) {
		this.place = place;
		this.grid = place.grid();
		solid = new boolean[grid.blocks.length];
		shades = new boolean[solid.length];
		light = new byte[solid.length];
		roofs = new int[grid.width * grid.depth];
	}

	static Built build(BlockStateModelSet models, Place place) {
		PlaceMesh mesh = new PlaceMesh(place);
		mesh.floodLight();
		return mesh.collect(models, Minecraft.getInstance().getBlockColors());
	}

	private void floodLight() {
		ArrayDeque<int[]> queue = new ArrayDeque<>();
		for (int y = 0; y < grid.height; y++) {
			for (int z = 0; z < grid.depth; z++) {
				for (int x = 0; x < grid.width; x++) {
					int at = grid.index(x, y, z);
					BlockState state = grid.get(x, y, z);
					solid[at] = state.isSolidRender();
					shades[at] = solid[at] || !state.isAir() && state.getLightEmission() == 0 && !state.propagatesSkylightDown();
					if (shades[at]) {
						roofs[z * grid.width + x] = y;
					}
					int glow = grid.isRoom(x, y, z) ? 14 : state.getLightEmission();
					if (glow > 0) {
						light[at] = (byte) glow;
						queue.add(new int[] {x, y, z});
					}
				}
			}
		}
		while (!queue.isEmpty()) {
			int[] from = queue.poll();
			int level = light[grid.index(from[0], from[1], from[2])] - 1;
			for (Direction direction : Direction.values()) {
				int x = from[0] + direction.getStepX();
				int y = from[1] + direction.getStepY();
				int z = from[2] + direction.getStepZ();
				if (level > 0 && grid.inside(x, y, z)) {
					int at = grid.index(x, y, z);
					if (!solid[at] && light[at] < level) {
						light[at] = (byte) level;
						queue.add(new int[] {x, y, z});
					}
				}
			}
		}
	}

	private Built collect(BlockStateModelSet models, BlockColors colors) {
		ByteBufferBuilder memory = new ByteBufferBuilder(4 << 20);
		BufferBuilder builder = new BufferBuilder(memory, PrimitiveTopology.QUADS, DefaultVertexFormat.POSITION_TEX_COLOR);
		List<int[]> swinging = new ArrayList<>();
		for (int y = 0; y < grid.height; y++) {
			for (int z = 0; z < grid.depth; z++) {
				for (int x = 0; x < grid.width; x++) {
					BlockState state = grid.get(x, y, z);
					if (state.isAir()) {
						continue;
					}
					if (state.is(Blocks.WATER)) {
						water(builder, models.getParticleMaterial(state).sprite(), x, y, z);
						continue;
					}
					if (state.getBlock() instanceof DoorBlock) {
						if (state.getValue(DoorBlock.HALF) == DoubleBlockHalf.LOWER) {
							swinging.add(new int[] {x, y, z});
						}
						continue;
					}
					block(builder, models, colors, x, y, z);
				}
			}
		}
		List<Door> doors = new ArrayList<>();
		for (int[] at : swinging) {
			int first = vertices / 4 * 6;
			block(builder, models, colors, at[0], at[1], at[2]);
			block(builder, models, colors, at[0], at[1] + 1, at[2]);
			doors.add(new Door(at[0], at[1], at[2], first, vertices / 4 * 6 - first));
		}
		return new Built(memory, builder.buildOrThrow(), List.copyOf(doors), new Ground(grid));
	}

	private void block(BufferBuilder builder, BlockStateModelSet models, BlockColors colors, int x, int y, int z) {
		BlockState state = grid.get(x, y, z);
		List<BlockStateModelPart> parts = new ArrayList<>();
		models.get(state).collectParts(RandomSource.create(state.getSeed(new BlockPos(x, y, z))), parts);
		for (BlockStateModelPart part : parts) {
			for (Direction side : Direction.values()) {
				if (shown(x + side.getStepX(), y + side.getStepY(), z + side.getStepZ(), side)) {
					for (BakedQuad quad : part.getQuads(side)) {
						add(builder, quad, state, colors, x, y, z);
					}
				}
			}
			for (BakedQuad quad : part.getQuads(null)) {
				add(builder, quad, state, colors, x, y, z);
			}
		}
	}

	private boolean shown(int x, int y, int z, Direction side) {
		if (!grid.inside(x, y, z)) {
			return side == Direction.UP;
		}
		return !solid[grid.index(x, y, z)];
	}

	private void add(BufferBuilder builder, BakedQuad quad, BlockState state, BlockColors colors, int x, int y, int z) {
		int tint = 0xFFFFFF;
		if (quad.materialInfo().isTinted()) {
			BlockTintSource source = colors.getTintSource(state, quad.materialInfo().tintIndex());
			if (source != null) {
				int own = grid.tint(x, y, z);
				tint = own != 0 ? own : source.color(state);
			}
		}
		boolean glows = state.getLightEmission() > 0
			&& (!state.is(Blocks.JACK_O_LANTERN) || quad.direction() == state.getValue(CarvedPumpkinBlock.FACING));
		boolean plant = state.getBlock() instanceof VegetationBlock;
		vertices += BakedQuad.VERTEX_COUNT;
		for (int i = 0; i < BakedQuad.VERTEX_COUNT; i++) {
			Vector3fc corner = quad.position(i);
			float px = x + corner.x();
			float py = y + corner.y();
			float pz = z + corner.z();
			if (glows) {
				rgb[0] = 1.7F;
				rgb[1] = 1.55F;
				rgb[2] = 1.3F;
			} else if (plant) {
				light(px, y, pz, Direction.UP);
			} else {
				light(px, py, pz, quad.direction());
			}
			long uv = quad.packedUV(i);
			builder.addVertex(px, py, pz)
				.setUv(UVPair.unpackU(uv), UVPair.unpackV(uv))
				.setColor(channel(0, tint >> 16), channel(1, tint >> 8), channel(2, tint), 255);
		}
	}

	/** The game draws water apart from the block models, so the pond's surface is made here. */
	private void water(BufferBuilder builder, TextureAtlasSprite sprite, int x, int y, int z) {
		int tint = place.water();
		vertices += BakedQuad.VERTEX_COUNT;
		float py = y + WATER_LEVEL;
		for (int i = 0; i < BakedQuad.VERTEX_COUNT; i++) {
			int dx = i >> 1;
			int dz = i == 1 || i == 2 ? 1 : 0;
			light(x + dx, py, z + dz, Direction.UP);
			builder.addVertex(x + dx, py, z + dz)
				.setUv(dx == 0 ? sprite.getU0() : sprite.getU1(), dz == 0 ? sprite.getV0() : sprite.getV1())
				.setColor(channel(0, tint >> 16), channel(1, tint >> 8), channel(2, tint), 255);
		}
	}

	private int channel(int index, int tint) {
		return Math.clamp(Math.round(rgb[index] * 127.5F * ((tint & 0xFF) / 255.0F)), 0, 255);
	}

	private void light(float px, float py, float pz, Direction side) {
		int nx = side.getStepX();
		int ny = side.getStepY();
		int nz = side.getStepZ();
		float ax = nx == 0 ? 0.49F : 0;
		float bx = 0;
		float ay = nx != 0 ? 0.49F : 0;
		float by = nz != 0 ? 0.49F : 0;
		float bz = nz == 0 ? 0.49F : 0;
		int open = 0;
		float lamp = 0;
		float sky = 0;
		float moon = 0;
		for (int i = 0; i < SAMPLES; i++) {
			int first = (i & 1) == 0 ? -1 : 1;
			int second = (i & 2) == 0 ? -1 : 1;
			float sx = px + nx * 0.5F + ax * first + bx * second;
			float sy = py + ny * 0.5F + ay * first + by * second;
			float sz = pz + nz * 0.5F + bz * second;
			int cx = (int) Math.floor(sx);
			int cy = (int) Math.floor(sy);
			int cz = (int) Math.floor(sz);
			if (!grid.inside(cx, cy, cz)) {
				open++;
				sky++;
				moon++;
				continue;
			}
			int at = grid.index(cx, cy, cz);
			if (solid[at]) {
				continue;
			}
			open++;
			lamp += light[at];
			sky += cy >= roofs[cz * grid.width + cx] ? 1 : 0.5F;
			moon += moonReaches(cx + 0.5F, cy + 0.5F, cz + 0.5F) ? 1 : 0;
		}
		float corners = 0.4F + 0.6F * open / SAMPLES;
		float glow = open == 0 ? 0 : (float) Math.pow(lamp / open / 15.0F, 1.7) * corners;
		float shade = ny > 0 ? 1.0F : ny < 0 ? 0.5F : nz != 0 ? 0.82F : 0.66F;
		float ambient = open == 0 ? 0.3F : sky / open * corners * shade;
		float facing = Math.max(0, nx * MOON.x + ny * MOON.y + nz * MOON.z);
		float direct = open == 0 ? 0 : moon / open * facing * corners;
		for (int c = 0; c < 3; c++) {
			rgb[c] = place.skyLight(c) * ambient + place.moonLight(c) * direct + LAMP_LIGHT[c] * place.lampLight() * glow * (0.7F + 0.3F * shade);
		}
	}

	private boolean moonReaches(float x, float y, float z) {
		for (float along = 0.6F; along < 44; along += 0.6F) {
			int cx = (int) Math.floor(x + MOON.x * along);
			int cy = (int) Math.floor(y + MOON.y * along);
			int cz = (int) Math.floor(z + MOON.z * along);
			if (!grid.inside(cx, cy, cz)) {
				return true;
			}
			if (shades[grid.index(cx, cy, cz)]) {
				return false;
			}
		}
		return true;
	}
}
