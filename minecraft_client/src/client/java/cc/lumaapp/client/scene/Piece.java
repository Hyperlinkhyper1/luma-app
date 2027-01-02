package cc.lumaapp.client.scene;

import com.mojang.renderpearl.api.buffers.GpuBufferSlice;

/** A part of a place's mesh that is drawn with a movement of its own, by its indices. */
public record Piece(GpuBufferSlice transforms, int first, int count) {
}
