package cc.lumaapp.client.entity;

import com.mojang.blaze3d.systems.RenderSystem;
import com.mojang.renderpearl.api.buffers.GpuBuffer;
import com.mojang.renderpearl.api.buffers.GpuBufferSlice;
import com.mojang.renderpearl.api.commands.GpuFence;
import java.util.ArrayList;
import java.util.List;
import org.lwjgl.system.MemoryUtil;

/** Buffers that are filled anew every frame, and only used again once the graphics card is done with them. */
final class FrameBuffers {
	private static final int SMALLEST = 1 << 14;
	private static final int SPARE = 6;

	private record Busy(GpuBuffer buffer, GpuFence fence) {
	}

	private final String label;
	private final int usage;
	private final List<GpuBuffer> free = new ArrayList<>();
	private final List<Busy> busy = new ArrayList<>();

	FrameBuffers(String label, int usage) {
		this.label = label;
		this.usage = usage | GpuBuffer.USAGE_MAP_WRITE;
	}

	GpuBuffer upload(long data, int size) {
		busy.removeIf(used -> {
			if (!used.fence.awaitCompletion(0)) {
				return false;
			}
			used.fence.close();
			free.add(used.buffer);
			return true;
		});
		GpuBuffer buffer = take(size);
		try (GpuBufferSlice.MappedView view = buffer.map(0, size, false, true)) {
			MemoryUtil.memCopy(data, MemoryUtil.memAddress(view.data()), size);
		}
		return buffer;
	}

	private GpuBuffer take(int size) {
		GpuBuffer best = null;
		for (GpuBuffer buffer : free) {
			if (buffer.size() >= size && (best == null || buffer.size() < best.size())) {
				best = buffer;
			}
		}
		if (best != null) {
			free.remove(best);
			return best;
		}
		while (free.size() > SPARE) {
			free.removeFirst().close();
		}
		long rounded = Math.max(SMALLEST, Integer.highestOneBit(size - 1) << 1);
		return RenderSystem.getDevice().createBuffer(() -> label, usage, rounded);
	}

	/** Call once everything that reads the buffer has been drawn. */
	void drawn(GpuBuffer buffer) {
		busy.add(new Busy(buffer, RenderSystem.getDevice().createCommandEncoder().createFence()));
	}
}
