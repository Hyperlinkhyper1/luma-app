package cc.lumaapp.client.entity;

import com.mojang.blaze3d.systems.RenderSystem;
import com.mojang.renderpearl.api.buffers.GpuBuffer;
import java.nio.ByteBuffer;
import java.util.ArrayList;
import java.util.List;
import net.minecraft.client.model.geom.ModelPart;
import org.joml.Matrix4f;
import org.lwjgl.system.MemoryUtil;

/** The shape of one entity model, kept on the graphics card. Only where its parts are changes from frame to frame. */
final class EntityMesh implements AutoCloseable {
	static final int VERTEX_SIZE = 28;
	/** Three rows of four floats: a matrix without its last row. */
	static final int BONE_SIZE = 48;

	private final ModelPart[] parts;
	private final int[] parents;
	/** Which bone a part moves, or -1 for a part without cubes of its own. */
	private final int[] bones;
	private final Matrix4f[] poses;
	private final boolean[] shown;
	final int boneCount;
	final int indexCount;
	final GpuBuffer vertices;

	private EntityMesh(List<ModelPart> parts, List<Integer> parents, int[] bones, int boneCount, int quads, GpuBuffer vertices) {
		this.parts = parts.toArray(ModelPart[]::new);
		this.parents = parents.stream().mapToInt(Integer::intValue).toArray();
		this.bones = bones;
		this.boneCount = boneCount;
		this.indexCount = quads * 6;
		this.vertices = vertices;
		poses = new Matrix4f[this.parts.length];
		for (int i = 0; i < poses.length; i++) {
			poses[i] = new Matrix4f();
		}
		shown = new boolean[this.parts.length];
	}

	/** Null for a model without anything to draw, or with faces that are not quads. */
	static EntityMesh of(ModelPart root) {
		List<ModelPart> parts = new ArrayList<>();
		List<Integer> parents = new ArrayList<>();
		collect(root, -1, parts, parents);
		int[] bones = new int[parts.size()];
		int boneCount = 0;
		int quads = 0;
		for (int i = 0; i < bones.length; i++) {
			int own = 0;
			for (ModelPart.Cube cube : parts.get(i).cubes) {
				for (ModelPart.Polygon polygon : cube.polygons) {
					if (polygon == null || polygon.vertices().length != 4) {
						return null;
					}
					own++;
				}
			}
			bones[i] = own > 0 ? boneCount++ : -1;
			quads += own;
		}
		if (quads == 0 || boneCount > Short.MAX_VALUE) {
			return null;
		}
		ByteBuffer data = MemoryUtil.memAlloc(quads * 4 * VERTEX_SIZE);
		try {
			for (int i = 0; i < bones.length; i++) {
				for (ModelPart.Cube cube : parts.get(i).cubes) {
					for (ModelPart.Polygon polygon : cube.polygons) {
						var normal = polygon.normal();
						for (ModelPart.Vertex vertex : polygon.vertices()) {
							data.putFloat(vertex.worldX()).putFloat(vertex.worldY()).putFloat(vertex.worldZ());
							data.putFloat(vertex.u()).putFloat(vertex.v());
							data.put(unit(normal.x())).put(unit(normal.y())).put(unit(normal.z())).put((byte) 0);
							data.putShort((short) bones[i]).putShort((short) 0);
						}
					}
				}
			}
			data.flip();
			GpuBuffer vertices = RenderSystem.getDevice().createBuffer(() -> "luma entity model", GpuBuffer.USAGE_VERTEX, data);
			return new EntityMesh(parts, parents, bones, boneCount, quads, vertices);
		} finally {
			MemoryUtil.memFree(data);
		}
	}

	private static byte unit(float value) {
		return (byte) Math.round(value * 127);
	}

	private static void collect(ModelPart part, int parent, List<ModelPart> parts, List<Integer> parents) {
		int index = parts.size();
		parts.add(part);
		parents.add(parent);
		for (ModelPart child : part.children.values()) {
			collect(child, index, parts, parents);
		}
	}

	/** Writes where every part is now. A hidden part gets a matrix of zeros, which leaves nothing of it to draw. */
	void writeBones(Matrix4f entity, long target) {
		for (int i = 0; i < parts.length; i++) {
			ModelPart part = parts[i];
			int parent = parents[i];
			boolean visible = part.visible && (parent < 0 || shown[parent]);
			shown[i] = visible;
			int bone = bones[i];
			if (!visible) {
				if (bone >= 0) {
					MemoryUtil.memSet(target + (long) bone * BONE_SIZE, 0, BONE_SIZE);
				}
				continue;
			}
			Matrix4f pose = poses[i].set(parent < 0 ? entity : poses[parent]);
			pose.translate(part.x / 16.0F, part.y / 16.0F, part.z / 16.0F);
			if (part.xRot != 0 || part.yRot != 0 || part.zRot != 0) {
				pose.rotateZYX(part.zRot, part.yRot, part.xRot);
			}
			if (part.xScale != 1 || part.yScale != 1 || part.zScale != 1) {
				pose.scale(part.xScale, part.yScale, part.zScale);
			}
			if (bone < 0) {
				continue;
			}
			long at = target + (long) bone * BONE_SIZE;
			if (part.skipDraw) {
				MemoryUtil.memSet(at, 0, BONE_SIZE);
				continue;
			}
			MemoryUtil.memPutFloat(at, pose.m00());
			MemoryUtil.memPutFloat(at + 4, pose.m10());
			MemoryUtil.memPutFloat(at + 8, pose.m20());
			MemoryUtil.memPutFloat(at + 12, pose.m30());
			MemoryUtil.memPutFloat(at + 16, pose.m01());
			MemoryUtil.memPutFloat(at + 20, pose.m11());
			MemoryUtil.memPutFloat(at + 24, pose.m21());
			MemoryUtil.memPutFloat(at + 28, pose.m31());
			MemoryUtil.memPutFloat(at + 32, pose.m02());
			MemoryUtil.memPutFloat(at + 36, pose.m12());
			MemoryUtil.memPutFloat(at + 40, pose.m22());
			MemoryUtil.memPutFloat(at + 44, pose.m32());
		}
	}

	@Override
	public void close() {
		vertices.close();
	}
}
