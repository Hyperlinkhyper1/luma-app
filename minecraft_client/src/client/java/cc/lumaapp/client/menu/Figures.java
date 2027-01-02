package cc.lumaapp.client.menu;

import cc.lumaapp.client.LumaClient;
import java.util.function.Supplier;
import net.minecraft.client.Minecraft;
import net.minecraft.client.renderer.entity.state.AvatarRenderState;
import net.minecraft.core.ClientAsset;
import net.minecraft.util.Util;
import net.minecraft.world.entity.player.PlayerModelPart;
import net.minecraft.world.entity.player.PlayerModelType;
import net.minecraft.world.entity.player.PlayerSkin;
import org.jspecify.annotations.Nullable;

/** The people behind the menu, before they are dressed: the player, and who is in the shops. */
final class Figures {
	static final int FULL_LIGHT = 15728880;
	private static @Nullable Supplier<PlayerSkin> skin;

	private Figures() {
	}

	/** The player in their own skin, with the layers they chose. */
	static AvatarRenderState player() {
		Minecraft minecraft = Minecraft.getInstance();
		if (skin == null) {
			skin = minecraft.getSkinManager().createLookup(minecraft.getGameProfile(), false);
		}
		AvatarRenderState player = new AvatarRenderState();
		player.skin = skin.get();
		player.ageInTicks = Util.getMillis() / 50.0F;
		player.lightCoords = FULL_LIGHT;
		player.mainArm = minecraft.options.mainHand().get();
		player.showHat = minecraft.options.isModelPartEnabled(PlayerModelPart.HAT);
		player.showJacket = minecraft.options.isModelPartEnabled(PlayerModelPart.JACKET);
		player.showLeftPants = minecraft.options.isModelPartEnabled(PlayerModelPart.LEFT_PANTS_LEG);
		player.showRightPants = minecraft.options.isModelPartEnabled(PlayerModelPart.RIGHT_PANTS_LEG);
		player.showLeftSleeve = minecraft.options.isModelPartEnabled(PlayerModelPart.LEFT_SLEEVE);
		player.showRightSleeve = minecraft.options.isModelPartEnabled(PlayerModelPart.RIGHT_SLEEVE);
		return player;
	}

	/** Someone in one of luma's own skins, which are in {@code textures/shop}. */
	static PlayerSkin ownSkin(String name) {
		var texture = new ClientAsset.ResourceTexture(LumaClient.id("shop/" + name), LumaClient.id("textures/shop/" + name + ".png"));
		return PlayerSkin.insecure(texture, null, null, PlayerModelType.WIDE);
	}

	/** {@code ticks} makes them breathe; one that stays 0 stands as still as a mannequin. */
	static AvatarRenderState wearing(PlayerSkin skin, float ticks) {
		AvatarRenderState state = new AvatarRenderState();
		state.skin = skin;
		state.ageInTicks = ticks;
		state.lightCoords = FULL_LIGHT;
		state.showHat = true;
		state.showJacket = true;
		state.showLeftPants = true;
		state.showRightPants = true;
		state.showLeftSleeve = true;
		state.showRightSleeve = true;
		return state;
	}
}
