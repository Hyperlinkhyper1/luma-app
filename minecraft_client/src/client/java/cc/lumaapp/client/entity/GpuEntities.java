package cc.lumaapp.client.entity;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.mc.EntityPass;
import com.mojang.blaze3d.pipeline.RenderPipeline;
import com.mojang.blaze3d.vertex.DefaultVertexFormat;
import com.mojang.blaze3d.vertex.VertexFormat;
import com.mojang.renderpearl.api.GpuFormat;
import com.mojang.renderpearl.api.pipeline.BindGroupLayout;
import com.mojang.renderpearl.api.pipeline.PrimitiveTopology;
import com.mojang.renderpearl.api.pipeline.UniformType;
import java.lang.reflect.Method;
import java.util.HashMap;
import java.util.IdentityHashMap;
import java.util.List;
import java.util.Map;
import java.util.function.BooleanSupplier;
import net.fabricmc.loader.api.FabricLoader;
import net.minecraft.client.Minecraft;
import net.minecraft.client.model.geom.EntityModelSet;
import net.minecraft.client.model.geom.ModelPart;
import net.minecraft.client.renderer.rendertype.RenderType;
import net.minecraft.resources.Identifier;
import net.minecraft.server.packs.resources.ResourceManager;
import org.jspecify.annotations.Nullable;
import org.spongepowered.asm.mixin.transformer.meta.MixinMerged;

/** Which entity models the graphics card can draw by itself, and what it needs for that. */
public final class GpuEntities {
	private static final Identifier SHADER = Identifier.withDefaultNamespace("core/entity");
	private static final Identifier SHADER_FILE = Identifier.withDefaultNamespace("shaders/core/entity.vsh");
	/** Mods that change how a model is drawn only to do it faster, or only the models of players, which stay with Minecraft. */
	private static final List<String> HARMLESS = List.of(
		"cc.lumaapp.", "net.fabricmc.", "net.caffeinemc.", "net.irisshaders.", "net.raphimc.immediatelyfast.", "dev.tr7zw.skinlayers.");
	/** A mod that makes new models all the time must not fill the graphics card with them. */
	private static final int MOST_MESHES = 2048;
	private static final int USES_BEFORE_KEPT = 3;

	private static final VertexFormat VERTEX = VertexFormat.builder(0)
		.addAttribute("Position", GpuFormat.RGB32_FLOAT)
		.addAttribute("UV0", GpuFormat.RG32_FLOAT)
		.addAttribute("Normal", GpuFormat.RGBA8_SNORM)
		.addAttribute("Part", GpuFormat.RG16_SINT)
		.build();
	private static final VertexFormat INSTANCE = VertexFormat.builder(1)
		.addAttribute("Color", GpuFormat.RGBA8_UNORM)
		.addAttribute("UV1", GpuFormat.RG16_SINT)
		.addAttribute("UV2", GpuFormat.RG16_SINT)
		.addAttribute("FirstBone", GpuFormat.RG16_SINT)
		.addAttribute("Sprite", GpuFormat.RGBA32_FLOAT)
		.build();
	private static final BindGroupLayout BONES = BindGroupLayout.builder()
		.withUniform("Bones", UniformType.TEXEL_BUFFER, GpuFormat.RGBA32_FLOAT)
		.build();

	private static final class Kept {
		private @Nullable EntityMesh mesh;
		private int uses;
		private boolean tried;
	}

	/** How many models were drawn this way, for the tests. */
	public static long drawn;
	private static final Map<ModelPart, Kept> MESHES = new IdentityHashMap<>();
	private static final Map<RenderType, RenderPipeline> TYPES = new IdentityHashMap<>();
	private static final Map<RenderPipeline, RenderPipeline> PIPELINES = new HashMap<>();
	private static @Nullable Boolean compatible;
	private static @Nullable BooleanSupplier shaderPack;
	private static @Nullable EntityModelSet modelsFrom;
	private static boolean ownShader;

	private GpuEntities() {
	}

	static boolean on() {
		if (!ClientConfig.get().gpuEntities || !compatible()) {
			return false;
		}
		Minecraft minecraft = Minecraft.getInstance();
		EntityModelSet models = minecraft.getModelManager().entityModels().get();
		if (models != modelsFrom) {
			modelsFrom = models;
			forget();
			ownShader = vanillaShader(minecraft.getResourceManager());
		}
		return ownShader && !shaderPack.getAsBoolean();
	}

	private static void forget() {
		for (Kept kept : MESHES.values()) {
			if (kept.mesh != null) {
				kept.mesh.close();
			}
		}
		MESHES.clear();
		TYPES.clear();
	}

	/** A resource pack with an entity shader of its own should be seen, so then Minecraft draws everything. */
	private static boolean vanillaShader(ResourceManager resources) {
		return resources.getResource(SHADER_FILE).map(file -> file.sourcePackId().equals("vanilla")).orElse(false);
	}

	/** Another mod that draws something else in place of a model's cubes would not be seen, so then this stays off. */
	private static boolean compatible() {
		if (compatible == null) {
			compatible = true;
			for (Class<?> type : List.of(ModelPart.class, ModelPart.Cube.class)) {
				for (Method method : type.getDeclaredMethods()) {
					MixinMerged merged = method.getAnnotation(MixinMerged.class);
					if (merged != null && HARMLESS.stream().noneMatch(merged.mixin()::startsWith)) {
						LumaClient.LOGGER.info("Entities are drawn the usual way, because {} changes their models", merged.mixin());
						compatible = false;
						return false;
					}
				}
			}
			shaderPack = irisShaders();
		}
		return compatible;
	}

	/** Shader packs bring their own way to draw entities. */
	private static BooleanSupplier irisShaders() {
		if (!FabricLoader.getInstance().isModLoaded("iris")) {
			return () -> false;
		}
		try {
			Class<?> api = Class.forName("net.irisshaders.iris.api.v0.IrisApi");
			Object iris = api.getMethod("getInstance").invoke(null);
			Method inUse = api.getMethod("isShaderPackInUse");
			return () -> {
				try {
					return (boolean) inUse.invoke(iris);
				} catch (ReflectiveOperationException e) {
					return true;
				}
			};
		} catch (ReflectiveOperationException e) {
			LumaClient.LOGGER.warn("Could not ask Iris about shader packs, so entities are drawn the usual way", e);
			return () -> true;
		}
	}

	static @Nullable EntityMesh mesh(ModelPart root) {
		Kept kept = MESHES.get(root);
		if (kept == null) {
			if (MESHES.size() >= MOST_MESHES) {
				return null;
			}
			kept = new Kept();
			MESHES.put(root, kept);
		}
		if (!kept.tried && ++kept.uses >= USES_BEFORE_KEPT) {
			kept.tried = true;
			kept.mesh = EntityMesh.of(root);
		}
		return kept.mesh;
	}

	/** How the graphics card draws this kind of model, or null when it has to go the usual way. */
	static @Nullable RenderPipeline pipeline(RenderType type) {
		if (TYPES.containsKey(type)) {
			return TYPES.get(type);
		}
		RenderPipeline pipeline = null;
		if (!type.hasBlending() && !type.sortOnUpload() && !type.isOutline()) {
			RenderPipeline original = EntityPass.pipeline(type.prepare());
			if (original != null && original.getPrimitiveTopology() == PrimitiveTopology.QUADS
				&& original.getVertexFormatBinding(0) == DefaultVertexFormat.ENTITY
				&& EntityPass.vertexShader(original).equals(SHADER)) {
				pipeline = PIPELINES.computeIfAbsent(original, GpuEntities::instanced);
			}
		}
		TYPES.put(type, pipeline);
		return pipeline;
	}

	/** The same pipeline, except for where its corners come from. */
	private static RenderPipeline instanced(RenderPipeline original) {
		RenderPipeline.Builder builder = RenderPipeline.builder()
			.withLocation(LumaClient.id(original.getLocation().getPath() + "_instanced"))
			.withVertexShader(LumaClient.id("core/entity"))
			.withFragmentShader(EntityPass.fragmentShader(original))
			.withBindGroupLayout(BONES)
			.withVertexBinding(0, VERTEX)
			.withVertexBinding(1, INSTANCE)
			.withPrimitiveTopology(PrimitiveTopology.QUADS)
			.withPolygonMode(original.getPolygonMode())
			.withCull(original.isCull());
		original.getBindGroupLayouts().forEach(builder::withBindGroupLayout);
		original.getShaderDefines().flags().forEach(builder::withShaderDefine);
		original.getShaderDefines().values().forEach((key, value) -> builder.withShaderDefine(key, Float.parseFloat(value)));
		if (original.getDepthStencilState() != null) {
			builder.withDepthStencilState(original.getDepthStencilState());
		}
		EntityPass.copyColorTargets(original, builder);
		return builder.build();
	}
}
