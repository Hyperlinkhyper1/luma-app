package cc.lumaapp.client.screenshot;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.mc.Game;
import com.mojang.blaze3d.pipeline.RenderTarget;
import com.mojang.blaze3d.platform.Window;
import com.mojang.blaze3d.systems.RenderSystem;
import net.fabricmc.loader.api.FabricLoader;
import net.minecraft.client.DeltaTracker;
import net.minecraft.client.Minecraft;
import net.minecraft.client.Screenshot;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.network.chat.Component;

/** Draws the moment once more at the size the player chose, off screen, and saves that. */
public final class SizedScreenshot {
	/** Shader packs build a picture up over a few frames, and start over when the size changes. */
	private static final int FRAMES_WITH_SHADERS = 8;

	private SizedScreenshot() {
	}

	/** False when the game's own screenshot of the window is the one to take. */
	public static boolean take(Minecraft minecraft) {
		Window window = minecraft.getWindow();
		int width = window.getWidth();
		int height = window.getHeight();
		ScreenshotSize.Pixels size = ClientConfig.get().screenshotSize.of(width, height)
			.within(RenderSystem.getDevice().getDeviceInfo().limits().maxTextureSize());
		if (size.width() == width && size.height() == height || !minecraft.isGameLoadFinished() || minecraft.gui.overlay() != null) {
			return false;
		}
		int guiScale = window.getGuiScale();
		float larger = Math.min(size.width() / (float) width, size.height() / (float) height);
		try {
			resize(minecraft, size.width(), size.height(), Math.max(1, Math.round(guiScale * larger)));
			int frames = FabricLoader.getInstance().isModLoaded("iris") ? FRAMES_WITH_SHADERS : 1;
			for (int i = 0; i < frames; i++) {
				draw(minecraft);
			}
			RenderTarget target = minecraft.gameRenderer.mainRenderTarget();
			if (target.width != size.width() || target.height != size.height()) {
				throw new IllegalStateException("Not enough video memory for " + size.width() + " × " + size.height());
			}
			Screenshot.grab(minecraft.gameDirectory, target, message -> minecraft.execute(() -> minecraft.showDebugChat(message)));
		} catch (RuntimeException e) {
			LumaClient.LOGGER.error("Could not take a screenshot of {} x {}", size.width(), size.height(), e);
			minecraft.showDebugChat(Component.translatable("screenshot.failure", String.valueOf(e.getMessage())));
		} finally {
			resize(minecraft, width, height, guiScale);
		}
		return true;
	}

	/** The game's own targets follow by themselves with the next frame it draws. */
	private static void resize(Minecraft minecraft, int width, int height, int guiScale) {
		Window window = minecraft.getWindow();
		int wide = window.getGuiScaledWidth();
		int high = window.getGuiScaledHeight();
		window.setWidth(width);
		window.setHeight(height);
		window.setGuiScale(guiScale);
		Screen screen = minecraft.gui.screen();
		if (screen != null && (window.getGuiScaledWidth() != wide || window.getGuiScaledHeight() != high)) {
			screen.resize(window.getGuiScaledWidth(), window.getGuiScaledHeight());
		}
	}

	/** What Minecraft.renderFrame does, without showing it. */
	private static void draw(Minecraft minecraft) {
		DeltaTracker time = minecraft.getDeltaTracker();
		try (var gizmos = minecraft.levelExtractor.collectPerFrameMainThreadGizmos()) {
			minecraft.gameRenderer.update(time);
			minecraft.gameRenderer.extract(time, true);
		}
		try (var gizmos = minecraft.levelRenderer.collectPerFrameRenderThreadGizmos()) {
			Game.render(minecraft.gameRenderer, time);
		}
		RenderSystem.getDevice().createCommandEncoder().submit();
		RenderSystem.getDynamicUniforms().reset();
		minecraft.levelRenderer.endFrame();
	}
}
