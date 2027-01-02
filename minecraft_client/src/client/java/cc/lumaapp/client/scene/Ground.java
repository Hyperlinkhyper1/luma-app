package cc.lumaapp.client.scene;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Comparator;
import java.util.List;
import java.util.PriorityQueue;
import org.joml.Vector2f;

/** Where people can walk in a place, and the way from one spot to another. */
public final class Ground {
	/** Half the width of someone who walks. */
	private static final float HALF = 0.3F;
	private static final int[][] STEPS = {{1, 0}, {-1, 0}, {0, 1}, {0, -1}, {1, 1}, {1, -1}, {-1, 1}, {-1, -1}};

	private final int width;
	private final int depth;
	private final float[] heights;

	Ground(BlockGrid grid) {
		width = grid.width;
		depth = grid.depth;
		heights = new float[width * depth];
		for (int z = 0; z < depth; z++) {
			for (int x = 0; x < width; x++) {
				heights[z * width + x] = grid.standing(x, z);
			}
		}
	}

	private record Reached(int cell, float far) {
	}

	/** How high the ground is, or NaN where nobody can stand. */
	public float height(float x, float z) {
		int cx = (int) Math.floor(x);
		int cz = (int) Math.floor(z);
		return cx < 0 || cz < 0 || cx >= width || cz >= depth ? Float.NaN : heights[cz * width + cx];
	}

	/** Whether there is room for someone around this spot. */
	public boolean free(float x, float z) {
		for (int corner = 0; corner < 4; corner++) {
			if (Float.isNaN(height(x + ((corner & 1) == 0 ? -HALF : HALF), z + ((corner & 2) == 0 ? -HALF : HALF)))) {
				return false;
			}
		}
		return true;
	}

	/** The corners to walk past to get as close to {@code to} as possible, the last one included. */
	List<Vector2f> path(Vector2f from, Vector2f to) {
		int start = nearest(from);
		int goal = (int) Math.floor(to.y) * width + (int) Math.floor(to.x);
		float[] far = new float[heights.length];
		int[] before = new int[heights.length];
		Arrays.fill(far, Float.MAX_VALUE);
		far[start] = 0;
		before[start] = -1;
		PriorityQueue<Reached> open = new PriorityQueue<>(Comparator.comparingDouble(Reached::far));
		open.add(new Reached(start, 0));
		int best = start;
		float closest = Float.MAX_VALUE;
		while (!open.isEmpty()) {
			Reached here = open.poll();
			if (here.far > far[here.cell]) {
				continue;
			}
			float left = middle(here.cell).distance(to);
			if (left < closest) {
				closest = left;
				best = here.cell;
			}
			if (here.cell == goal) {
				break;
			}
			int x = here.cell % width;
			int z = here.cell / width;
			for (int[] step : STEPS) {
				// Diagonally only when nothing sticks out into the way.
				if (!open(x + step[0], z + step[1]) || !open(x + step[0], z) || !open(x, z + step[1])) {
					continue;
				}
				int next = (z + step[1]) * width + x + step[0];
				float reached = here.far + (step[0] != 0 && step[1] != 0 ? 1.4142F : 1);
				if (reached < far[next]) {
					far[next] = reached;
					before[next] = here.cell;
					open.add(new Reached(next, reached));
				}
			}
		}
		List<Vector2f> cells = new ArrayList<>();
		for (int cell = best; cell != -1; cell = before[cell]) {
			cells.addFirst(middle(cell));
		}
		if (best == goal && free(to.x, to.y)) {
			cells.add(new Vector2f(to));
		}
		return straightened(from, cells);
	}

	/** Leaves out every corner that can be cut. */
	private List<Vector2f> straightened(Vector2f from, List<Vector2f> cells) {
		List<Vector2f> path = new ArrayList<>();
		Vector2f at = from;
		int next = 0;
		while (next < cells.size()) {
			int furthest = next;
			for (int i = cells.size() - 1; i > next; i--) {
				if (clear(at, cells.get(i))) {
					furthest = i;
					break;
				}
			}
			at = cells.get(furthest);
			path.add(at);
			next = furthest + 1;
		}
		return path;
	}

	private boolean clear(Vector2f from, Vector2f to) {
		int steps = (int) Math.ceil(from.distance(to) / 0.15F);
		for (int i = 1; i <= steps; i++) {
			float part = i / (float) steps;
			if (!free(from.x + (to.x - from.x) * part, from.y + (to.y - from.y) * part)) {
				return false;
			}
		}
		return true;
	}

	private Vector2f middle(int cell) {
		return new Vector2f(cell % width + 0.5F, cell / width + 0.5F);
	}

	private boolean open(int x, int z) {
		return x >= 0 && z >= 0 && x < width && z < depth && !Float.isNaN(heights[z * width + x]);
	}

	private int nearest(Vector2f spot) {
		int best = 0;
		float closest = Float.MAX_VALUE;
		for (int cell = 0; cell < heights.length; cell++) {
			float away = middle(cell).distanceSquared(spot);
			if (away < closest && open(cell % width, cell / width)) {
				closest = away;
				best = cell;
			}
		}
		return best;
	}
}
