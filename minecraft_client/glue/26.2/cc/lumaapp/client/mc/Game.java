package cc.lumaapp.client.mc;

import com.mojang.blaze3d.platform.InputConstants;
import com.mojang.blaze3d.platform.NativeImage;
import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Objects;
import net.minecraft.client.DeltaTracker;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.gui.screens.friends.FriendsOverlayScreen;
import net.minecraft.client.gui.screens.options.OptionsScreen;
import net.minecraft.client.gui.screens.options.WorldOptionsScreen;
import net.minecraft.client.multiplayer.ClientLevel;
import net.minecraft.client.renderer.GameRenderer;
import net.minecraft.client.resources.sounds.SimpleSoundInstance;
import net.minecraft.server.packs.PackResources;
import net.minecraft.server.packs.repository.Pack;
import net.minecraft.server.packs.repository.PackDetector;
import net.minecraft.sounds.SoundEvents;
import net.minecraft.util.Util;
import net.minecraft.world.level.validation.ForbiddenSymlinkInfo;
import org.jspecify.annotations.Nullable;

/** Small things the game does a little differently from version to version. */
public final class Game {
	private Game() {
	}

	public static boolean isLeft(int button) {
		return button == InputConstants.MOUSE_BUTTON_LEFT;
	}

	public static boolean isRight(int button) {
		return button == InputConstants.MOUSE_BUTTON_RIGHT;
	}

	public static void openFolder(Path folder) {
		Util.getPlatform().openPath(folder);
	}

	/** Draws what was extracted into the main target. */
	public static void render(GameRenderer renderer, DeltaTracker time) {
		renderer.render(time, true);
	}

	/** Decides how biomes run into each other; the server only sends it in this form. */
	public static @Nullable Long biomeSeed(ClientLevel level) {
		return level.getBiomeManager().biomeZoomSeed;
	}

	public static void clickSound() {
		Minecraft.getInstance().getSoundManager().play(SimpleSoundInstance.forUI(SoundEvents.UI_BUTTON_CLICK, 1.0F));
	}

	public static Screen options(Screen parent) {
		return new OptionsScreen(parent, Minecraft.getInstance().options, false);
	}

	public static Screen friends(Screen parent) {
		return new FriendsOverlayScreen(parent);
	}

	public static Screen worldOptions(Screen parent) {
		return new WorldOptionsScreen(parent, Objects.requireNonNull(Minecraft.getInstance().level));
	}

	/** The pack.png of a resource pack, if it has one. */
	public static @Nullable NativeImage packPicture(Pack pack) throws IOException {
		try (PackResources resources = pack.open()) {
			var picture = resources.getRootResource("pack.png");
			if (picture == null) {
				return null;
			}
			try (InputStream in = picture.get()) {
				return NativeImage.read(in);
			}
		}
	}

	/** Whether the game would take this file or folder as a pack. */
	public static boolean isPack(Path file) {
		var detector = new PackDetector<Path>(Minecraft.getInstance().directoryValidator()) {
			@Override
			protected Path createZipPack(Path content) {
				return content;
			}

			@Override
			protected Path createDirectoryPack(Path content) {
				return content;
			}
		};
		try {
			List<ForbiddenSymlinkInfo> links = new ArrayList<>();
			return detector.detectPackResources(file, links) != null && links.isEmpty();
		} catch (IOException e) {
			return false;
		}
	}
}
