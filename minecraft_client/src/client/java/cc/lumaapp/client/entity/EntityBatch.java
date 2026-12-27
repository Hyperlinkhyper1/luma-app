package cc.lumaapp.client.entity;

import cc.lumaapp.client.mc.EntityPass;
import com.mojang.blaze3d.pipeline.RenderPipeline;
import com.mojang.blaze3d.systems.RenderSystem;
import com.mojang.renderpearl.api.buffers.GpuBuffer;
import com.mojang.renderpearl.api.pipeline.PrimitiveTopology;
import it.unimi.dsi.fastutil.longs.LongOpenHashSet;
import java.util.ArrayList;
import java.util.List;
import net.minecraft.client.model.Model;
import net.minecraft.client.model.geom.ModelPart;
import net.minecraft.client.renderer.feature.ModelFeatureRenderer;
import net.minecraft.client.renderer.feature.submit.SubmitNode;
import net.minecraft.client.renderer.rendertype.PreparedRenderType;
import net.minecraft.client.renderer.rendertype.RenderType;
import org.joml.Matrix4f;
import org.jspecify.annotations.Nullable;
import org.lwjgl.system.MemoryUtil;

/**
 * Draws the models of one frame on the graphics card. Minecraft works out every corner of every model on the
 * processor and sends them all over each frame. Here a model's shape is sent once; a frame only says where its parts
 * are, and models of the same shape and texture go in a single draw.
 */
public final class EntityBatch {
	/** What every graphics card can read from one buffer: 65536 rows of four floats. */
	private static final int MOST_BONES = 65536 / 3;
	/** Below this, the extra buffers cost more than they save. */
	private static final int FEWEST_MODELS = 12;
	private static final int INSTANCE_SIZE = 32;

	/** Models of one shape and texture, drawn together. */
	public static final class Draw {
		public final PreparedRenderType type;
		public final RenderPipeline pipeline;
		public final GpuBuffer vertices;
		public final int indexCount;
		public int firstInstance;
		public int count;
		private final EntityMesh mesh;
		private long instances = MemoryUtil.nmemAlloc(8L * INSTANCE_SIZE);
		private int room = 8;

		private Draw(PreparedRenderType type, RenderPipeline pipeline, EntityMesh mesh) {
			this.type = type;
			this.pipeline = pipeline;
			this.mesh = mesh;
			vertices = mesh.vertices;
			indexCount = mesh.indexCount;
		}

		private long next() {
			if (count == room) {
				room *= 2;
				instances = MemoryUtil.nmemRealloc(instances, (long) room * INSTANCE_SIZE);
			}
			return instances + (long) count++ * INSTANCE_SIZE;
		}
	}

	private static final FrameBuffers BONES = new FrameBuffers("luma entity bones", GpuBuffer.USAGE_UNIFORM_TEXEL_BUFFER);
	private static final FrameBuffers INSTANCES = new FrameBuffers("luma entity instances", GpuBuffer.USAGE_VERTEX);
	private static final float[] UV = new float[4];

	private final LongOpenHashSet onProcessor = new LongOpenHashSet();
	private final List<List<Draw>> groups = new ArrayList<>();
	private boolean active;
	private boolean groupTaken;
	private int models;
	private int boneCount;
	private long bones;
	private int boneRoom;
	private @Nullable RenderType lastType;
	private @Nullable PreparedRenderType lastPrepared;
	private @Nullable GpuBuffer boneBuffer;
	private @Nullable GpuBuffer instanceBuffer;

	/** Decides which models go to the graphics card, before any is prepared. */
	public void begin(List<SubmitNode> submits) {
		groups.clear();
		onProcessor.clear();
		models = 0;
		boneCount = 0;
		active = GpuEntities.on();
		if (!active) {
			return;
		}
		int fits = 0;
		int room = 0;
		for (SubmitNode node : submits) {
			if (node instanceof ModelFeatureRenderer.Submit<?> submit) {
				EntityMesh mesh = canDraw(submit) ? GpuEntities.mesh(submit.model().root()) : null;
				if (mesh != null && room + mesh.boneCount <= MOST_BONES) {
					room += mesh.boneCount;
					fits++;
				} else {
					onProcessor.add(place(submit));
				}
			}
		}
		active = fits >= FEWEST_MODELS;
		if (active && room > boneRoom) {
			boneRoom = Math.min(MOST_BONES, room * 2);
			bones = MemoryUtil.nmemRealloc(bones, (long) boneRoom * EntityMesh.BONE_SIZE);
		}
	}

	private static boolean canDraw(ModelFeatureRenderer.Submit<?> submit) {
		return submit.sheetedDecalPose() == null && GpuEntities.pipeline(submit.renderType()) != null;
	}

	/**
	 * Where an entity stands. Its layers (a collar, the marks of a horse) lie exactly on its body, so when one of them
	 * has to be worked out by the processor the others are too: a rounding apart, they would flicker through each other.
	 */
	private static long place(ModelFeatureRenderer.Submit<?> submit) {
		Matrix4f pose = submit.pose().pose();
		long x = Float.floatToRawIntBits(pose.m30());
		long y = Float.floatToRawIntBits(pose.m31());
		long z = Float.floatToRawIntBits(pose.m32());
		return (x * 0x9E3779B97F4A7C15L ^ y) * 0xC2B2AE3D27D4EB4FL ^ z;
	}

	public void beginGroup(boolean strictlyOrdered) {
		groupTaken = active && !strictlyOrdered;
		lastType = null;
		groups.add(new ArrayList<>());
	}

	/** True when the graphics card draws this model, so Minecraft has nothing left to do for it. */
	public <S> boolean take(ModelFeatureRenderer.Submit<S> submit) {
		if (!groupTaken || !canDraw(submit) || onProcessor.contains(place(submit))) {
			return false;
		}
		Model<? super S> model = submit.model();
		ModelPart root = model.root();
		EntityMesh mesh = GpuEntities.mesh(root);
		if (mesh == null || boneCount + mesh.boneCount > boneRoom) {
			return false;
		}
		model.setupAnim(submit.state());
		mesh.writeBones(submit.pose().pose(), bones + (long) boneCount * EntityMesh.BONE_SIZE);

		long at = draw(submit.renderType(), mesh).next();
		int color = submit.tintedColor();
		MemoryUtil.memPutByte(at, (byte) (color >> 16));
		MemoryUtil.memPutByte(at + 1, (byte) (color >> 8));
		MemoryUtil.memPutByte(at + 2, (byte) color);
		MemoryUtil.memPutByte(at + 3, (byte) (color >>> 24));
		MemoryUtil.memPutInt(at + 4, submit.overlayCoords());
		MemoryUtil.memPutInt(at + 8, submit.lightCoords());
		MemoryUtil.memPutInt(at + 12, boneCount);
		EntityPass.uv(submit, UV);
		for (int i = 0; i < 4; i++) {
			MemoryUtil.memPutFloat(at + 16 + i * 4L, UV[i]);
		}
		boneCount += mesh.boneCount;
		models++;
		return true;
	}

	private Draw draw(RenderType type, EntityMesh mesh) {
		List<Draw> draws = groups.getLast();
		if (type != lastType) {
			lastType = type;
			lastPrepared = type.prepare();
		}
		for (int i = draws.size() - 1; i >= 0; i--) {
			Draw draw = draws.get(i);
			if (draw.mesh == mesh && draw.type == lastPrepared) {
				return draw;
			}
		}
		Draw draw = new Draw(lastPrepared, GpuEntities.pipeline(type), mesh);
		draws.add(draw);
		return draw;
	}

	/** Sends what was collected. Nothing can be sent anymore while a render pass is open. */
	public void upload() {
		if (models == 0) {
			return;
		}
		long all = MemoryUtil.nmemAlloc((long) models * INSTANCE_SIZE);
		int first = 0;
		int mostIndices = 0;
		for (List<Draw> draws : groups) {
			for (Draw draw : draws) {
				MemoryUtil.memCopy(draw.instances, all + (long) first * INSTANCE_SIZE, (long) draw.count * INSTANCE_SIZE);
				MemoryUtil.nmemFree(draw.instances);
				draw.instances = 0;
				draw.firstInstance = first;
				first += draw.count;
				mostIndices = Math.max(mostIndices, draw.indexCount);
			}
		}
		boneBuffer = BONES.upload(bones, boneCount * EntityMesh.BONE_SIZE);
		instanceBuffer = INSTANCES.upload(all, models * INSTANCE_SIZE);
		MemoryUtil.nmemFree(all);
		RenderSystem.getSequentialBuffer(PrimitiveTopology.QUADS).getBuffer(mostIndices);
		GpuEntities.drawn += models;
	}

	/** The draws of a group, or an empty list when Minecraft does all of it. */
	public List<Draw> draws(int group) {
		return group < groups.size() ? groups.get(group) : List.of();
	}

	public GpuBuffer bones() {
		return boneBuffer;
	}

	public GpuBuffer instances() {
		return instanceBuffer;
	}

	public void end() {
		if (boneBuffer != null) {
			BONES.drawn(boneBuffer);
			INSTANCES.drawn(instanceBuffer);
			boneBuffer = null;
			instanceBuffer = null;
		}
		groups.clear();
		lastType = null;
		lastPrepared = null;
	}
}
