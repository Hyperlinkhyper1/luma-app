package cc.lumaapp.client.scene;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.menu.Neighbours;
import com.mojang.blaze3d.vertex.PoseStack;
import java.lang.reflect.Constructor;
import java.lang.reflect.Method;
import java.lang.reflect.Proxy;
import java.util.HashMap;
import java.util.IdentityHashMap;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import net.minecraft.client.Minecraft;
import net.minecraft.client.model.HumanoidModel;
import net.minecraft.client.model.player.PlayerModel;
import net.minecraft.client.renderer.SubmitNodeCollector;
import net.minecraft.client.renderer.entity.state.AvatarRenderState;
import net.minecraft.resources.Identifier;
import net.minecraft.util.Util;
import net.minecraft.world.entity.player.PlayerModelType;
import org.jspecify.annotations.Nullable;

/**
 * Draws Essential's equipped cosmetics on the main-menu player when Essential is installed.
 * Uses reflection so luma_client has no compile-time dependency on Essential and fails
 * softly if Essential's internals change in a future release.
 */
final class EssentialCosmetics {
	private record ModelKey(Object cosmetic, @Nullable String variant, Object skinModel) {
	}

	private static boolean tried;
	private static @Nullable Handles handles;
	private static @Nullable Object wearablesManager;
	private static @Nullable Object lastSkinModel;
	private static @Nullable Map<?, ?> lastEquipped;
	private static int lastLoadedModels = -1;
	private static final Map<ModelKey, CompletableFuture<?>> MODEL_FUTURES = new HashMap<>();
	private static final long STARTED_AT = Util.getMillis();

	private EssentialCosmetics() {
	}

	static void submit(PlayerModel model, PoseStack pose, SubmitNodeCollector submits, AvatarRenderState player) {
		if (!Neighbours.hasEssential()) {
			return;
		}
		Handles h = handles();
		if (h == null) {
			return;
		}
		try {
			if (!Boolean.TRUE.equals(h.getEssentialEnabled.invoke(h.essentialConfig))) {
				return;
			}
			Object essential = h.essentialInstance.invoke(null);
			if (essential == null) {
				return;
			}
			Object connectionManager = h.getConnectionManager.invoke(essential);
			if (connectionManager == null) {
				return;
			}
			Object cosmeticsManager = h.getCosmeticsManager.invoke(connectionManager);
			if (cosmeticsManager == null) {
				return;
			}
			UUID profileId = Minecraft.getInstance().getUser().getProfileId();
			Map<?, ?> equipped = (Map<?, ?>) h.getVisibleCosmetics.invoke(cosmeticsManager, profileId);
			if (equipped == null || equipped.isEmpty()) {
				return;
			}
			Object skinModel = player.skin.model() == PlayerModelType.SLIM ? h.modelAlex : h.modelSteve;
			Object modelLoader = h.getModelLoader.invoke(cosmeticsManager);
			if (modelLoader == null) {
				return;
			}
			Map<Object, Object> loaded = new IdentityHashMap<>();
			for (Object each : equipped.values()) {
				Object cosmetic = h.equippedGetCosmetic.invoke(each);
				if (cosmetic == null) {
					continue;
				}
				String variant = (String) h.equippedGetVariant.invoke(each);
				ModelKey key = new ModelKey(cosmetic, variant, skinModel);
				CompletableFuture<?> future = MODEL_FUTURES.get(key);
				if (future == null) {
					future = (CompletableFuture<?>) h.getModel.invoke(modelLoader, cosmetic, variant, skinModel, h.priorityHigh);
					if (future != null) {
						MODEL_FUTURES.put(key, future);
					}
				}
				if (future != null && future.isDone() && !future.isCompletedExceptionally()) {
					Object bedrockModel = future.getNow(null);
					if (bedrockModel != null) {
						loaded.put(cosmetic, bedrockModel);
					}
				}
			}
			if (loaded.isEmpty()) {
				return;
			}
			if (wearablesManager == null) {
				wearablesManager = h.wearablesCtor.newInstance(h.renderBackend, h.queryEntity(profileId), h.animationTargets, h.noopCallback);
				lastEquipped = null;
			}
			if (skinModel != lastSkinModel || !equipped.equals(lastEquipped) || loaded.size() != lastLoadedModels) {
				Object state = h.cosmeticsStateCtor.newInstance(skinModel, equipped, loaded, h.emptyArmor);
				h.wearablesUpdateState.invoke(wearablesManager, state);
				lastSkinModel = skinModel;
				lastEquipped = new HashMap<>(equipped);
				lastLoadedModels = loaded.size();
			}
			h.wearablesUpdate.invoke(wearablesManager);
			Map<?, ?> activeModels = (Map<?, ?>) h.wearablesGetModels.invoke(wearablesManager);
			if (activeModels == null || activeModels.isEmpty()) {
				return;
			}
			Object playerPose = h.toPose.invoke(null, model);
			Object queue = h.commandQueueCtor.newInstance(submits);
			Object provider = Proxy.newProxyInstance(
				h.commandQueueProviderClass.getClassLoader(),
				new Class<?>[] {h.commandQueueProviderClass},
				(proxy, method, args) -> method.getName().equals("forCosmetic") ? queue : null
			);
			Object skinTexture = h.skinTextureCtor.newInstance(player.skin.body().texturePath());
			pose.pushPose();
			try {
				pose.translate(0.0F, 1.5F, 0.0F);
				Object uStack = h.uMatrixStackCtor.newInstance(pose);
				Object commonStack = h.toCommon.invoke(null, uStack);
				h.wearablesRender.invoke(wearablesManager, commonStack, provider, player.lightCoords, playerPose, skinTexture, h.allParts);
			} finally {
				pose.popPose();
			}
		} catch (Throwable e) {
			LumaClient.LOGGER.warn("Could not draw Essential cosmetics on the main menu", e);
			handles = null;
		}
	}

	static void release() {
		wearablesManager = null;
		lastSkinModel = null;
		lastEquipped = null;
		lastLoadedModels = -1;
		MODEL_FUTURES.clear();
	}

	private static @Nullable Handles handles() {
		if (!tried) {
			tried = true;
			try {
				handles = new Handles();
			} catch (Throwable e) {
				LumaClient.LOGGER.warn("Could not hook Essential cosmetics for the main menu", e);
			}
		}
		return handles;
	}

	@SuppressWarnings({"unchecked", "rawtypes"})
	private static final class Handles {
		final Object essentialConfig;
		final Method getEssentialEnabled;
		final Method essentialInstance;
		final Method getConnectionManager;
		final Method getCosmeticsManager;
		final Method getVisibleCosmetics;
		final Method getModelLoader;
		final Method getModel;
		final Object priorityHigh;
		final Object modelSteve;
		final Object modelAlex;
		final Method equippedGetCosmetic;
		final Method equippedGetVariant;
		final Object renderBackend;
		final Object emptyArmor;
		final Constructor<?> cosmeticsStateCtor;
		final Constructor<?> wearablesCtor;
		final Method wearablesUpdateState;
		final Method wearablesUpdate;
		final Method wearablesGetModels;
		final Method wearablesRender;
		final Class<?> commandQueueProviderClass;
		final Method toPose;
		final Constructor<?> uMatrixStackCtor;
		final Method toCommon;
		final Constructor<?> commandQueueCtor;
		final Constructor<?> skinTextureCtor;
		final Object allParts;
		final Set<?> animationTargets;
		final Object noopCallback;
		final Class<?> molangQueryEntityClass;
		final Object locatorZero;
		final @Nullable Object uuidCompanion;
		final @Nullable Method uuidFromLongs;

		Handles() throws Exception {
			Class<?> configClass = Class.forName("gg.essential.config.EssentialConfig");
			essentialConfig = configClass.getField("INSTANCE").get(null);
			getEssentialEnabled = configClass.getMethod("getEssentialEnabled");

			Class<?> essentialClass = Class.forName("gg.essential.Essential");
			essentialInstance = essentialClass.getMethod("getInstance");
			getConnectionManager = essentialClass.getMethod("getConnectionManager");

			Class<?> connectionManagerClass = getConnectionManager.getReturnType();
			getCosmeticsManager = connectionManagerClass.getMethod("getCosmeticsManager");

			Class<?> cosmeticsManagerClass = getCosmeticsManager.getReturnType();
			getVisibleCosmetics = cosmeticsManagerClass.getMethod("getVisibleCosmetics", UUID.class);
			getModelLoader = cosmeticsManagerClass.getMethod("getModelLoader");

			Class<?> cosmeticClass = Class.forName("gg.essential.network.cosmetics.Cosmetic");
			Class<? extends Enum> modelEnumClass = (Class<? extends Enum>) Class.forName("gg.essential.mod.Model");
			Class<? extends Enum> priorityEnumClass = (Class<? extends Enum>) Class.forName("gg.essential.network.connectionmanager.cosmetics.AssetLoader$Priority");
			getModel = getModelLoader.getReturnType().getMethod("getModel", cosmeticClass, String.class, modelEnumClass, priorityEnumClass);
			priorityHigh = Enum.valueOf(priorityEnumClass, "High");
			modelSteve = Enum.valueOf(modelEnumClass, "STEVE");
			modelAlex = Enum.valueOf(modelEnumClass, "ALEX");

			Class<?> equippedClass = Class.forName("gg.essential.cosmetics.EquippedCosmetic");
			equippedGetCosmetic = equippedClass.getMethod("getCosmetic");
			equippedGetVariant = equippedClass.getMethod("getVariant");

			Class<?> backendClass = Class.forName("gg.essential.model.backend.minecraft.MinecraftRenderBackend");
			renderBackend = backendClass.getField("INSTANCE").get(null);
			Class<?> backendInterface = Class.forName("gg.essential.model.backend.RenderBackend");

			Class<?> armorSlotsClass = Class.forName("gg.essential.cosmetics.ArmorSlots");
			emptyArmor = armorSlotsClass.getConstructor(byte.class).newInstance((byte) 0);

			Class<?> cosmeticsStateClass = Class.forName("gg.essential.cosmetics.CosmeticsState");
			cosmeticsStateCtor = cosmeticsStateClass.getConstructor(modelEnumClass, Map.class, Map.class, armorSlotsClass);

			molangQueryEntityClass = Class.forName("gg.essential.model.molang.MolangQueryEntity");
			Class<?> function2Class = Class.forName("kotlin.jvm.functions.Function2");
			Class<?> wearablesClass = Class.forName("gg.essential.cosmetics.WearablesManager");
			wearablesCtor = wearablesClass.getConstructor(backendInterface, molangQueryEntityClass, Set.class, function2Class);
			wearablesUpdateState = wearablesClass.getMethod("updateState", cosmeticsStateClass);
			wearablesUpdate = wearablesClass.getMethod("update");
			wearablesGetModels = wearablesClass.getMethod("getModels");

			commandQueueProviderClass = Class.forName("gg.essential.cosmetics.WearablesManager$CommandQueueProvider");
			Method foundRender = null;
			for (Method candidate : wearablesClass.getMethods()) {
				if (candidate.getName().startsWith("render-") && candidate.getParameterCount() == 6
					&& candidate.getParameterTypes()[1] == commandQueueProviderClass) {
					foundRender = candidate;
					break;
				}
			}
			if (foundRender == null) {
				throw new NoSuchMethodException("WearablesManager.render-*");
			}
			wearablesRender = foundRender;

			toPose = Class.forName("gg.essential.model.backend.minecraft.PlayerPoseKt").getMethod("toPose", HumanoidModel.class);
			Class<?> uMatrixStackClass = Class.forName("gg.essential.universal.UMatrixStack");
			uMatrixStackCtor = uMatrixStackClass.getConstructor(PoseStack.class);
			toCommon = Class.forName("gg.essential.util.ExtensionsKt").getMethod("toCommon", uMatrixStackClass);
			commandQueueCtor = Class.forName("gg.essential.model.backend.minecraft.MinecraftRenderBackend$MinecraftCommandQueue")
				.getConstructor(SubmitNodeCollector.class);
			skinTextureCtor = Class.forName("gg.essential.model.backend.minecraft.MinecraftRenderBackend$SkinTexture")
				.getConstructor(Identifier.class);
			allParts = Class.forName("gg.essential.model.EnumPart").getMethod("getEntriesSet").invoke(null);

			Class<? extends Enum> targetEnum = (Class<? extends Enum>) Class.forName("gg.essential.cosmetics.events.AnimationTarget");
			animationTargets = Set.of(Enum.valueOf(targetEnum, "SELF"));

			Object unit = Class.forName("kotlin.Unit").getField("INSTANCE").get(null);
			noopCallback = Proxy.newProxyInstance(
				function2Class.getClassLoader(),
				new Class<?>[] {function2Class},
				(proxy, method, args) -> unit
			);
			locatorZero = Class.forName("gg.essential.model.ParticleSystem$Locator$Zero").getField("INSTANCE").get(null);

			Object companion = null;
			Method fromLongs = null;
			try {
				Class<?> uuidClass = Class.forName("kotlin.uuid.Uuid");
				companion = uuidClass.getField("Companion").get(null);
				fromLongs = companion.getClass().getMethod("fromLongs", long.class, long.class);
			} catch (ReflectiveOperationException ignored) {
			}
			uuidCompanion = companion;
			uuidFromLongs = fromLongs;
		}

		Object queryEntity(UUID profileId) {
			Object ktUuid = toKotlinUuid(profileId);
			return Proxy.newProxyInstance(
				molangQueryEntityClass.getClassLoader(),
				new Class<?>[] {molangQueryEntityClass},
				(proxy, method, args) -> switch (method.getName()) {
					case "getLifeTime", "getTime" -> (Util.getMillis() - STARTED_AT) / 1000.0F;
					case "getModifiedDistanceMoved", "getModifiedMoveSpeed" -> 0.0F;
					case "getLocator" -> locatorZero;
					case "getUuid" -> ktUuid;
					default -> null;
				}
			);
		}

		private @Nullable Object toKotlinUuid(UUID profileId) {
			if (uuidCompanion == null || uuidFromLongs == null) {
				return null;
			}
			try {
				return uuidFromLongs.invoke(uuidCompanion, profileId.getMostSignificantBits(), profileId.getLeastSignificantBits());
			} catch (ReflectiveOperationException e) {
				return null;
			}
		}
	}
}
