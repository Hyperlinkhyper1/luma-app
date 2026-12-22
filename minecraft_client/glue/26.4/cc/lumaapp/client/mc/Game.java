package cc.lumaapp.client.mc;

import com.mojang.blaze3d.Blaze3D;
import com.mojang.blaze3d.platform.InputConstants;
import java.nio.file.Path;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.gui.screens.friends.FriendsOverlayScreen;
import net.minecraft.client.gui.screens.options.OptionsScreen;
import net.minecraft.client.resources.sounds.SimpleSoundInstance;
import net.minecraft.sounds.SoundEvents;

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
		Blaze3D.openPath(folder);
	}

	public static void clickSound() {
		Minecraft.getInstance().getSoundManager().play(SimpleSoundInstance.forUI(SoundEvents.UI_BUTTON_CLICK));
	}

	public static Screen options(Screen parent) {
		return new OptionsScreen(parent, Minecraft.getInstance().options);
	}

	public static Screen friends(Screen parent) {
		return new FriendsOverlayScreen(Minecraft.getInstance(), parent);
	}
}
