package cc.lumaapp.client.menu;

import cc.lumaapp.client.scene.Look;
import cc.lumaapp.client.scene.SceneRenderer;
import cc.lumaapp.client.scene.SceneState;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Palette;
import cc.lumaapp.client.wardrobe.Dressing;
import cc.lumaapp.client.wardrobe.Wardrobe;
import java.util.function.Supplier;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.screens.TitleScreen;
import net.minecraft.client.renderer.entity.state.AvatarRenderState;
import net.minecraft.util.Util;
import net.minecraft.world.entity.player.PlayerModelPart;
import net.minecraft.world.entity.player.PlayerSkin;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import org.jspecify.annotations.Nullable;

/**
 * The village at night, in the season and weather of {@link Look}. The main menu shows it as it is, and every screen
 * opened from there has it blurred behind it, so the camera is shared.
 */
public final class Backdrop {
	private static final int FULL_LIGHT = 15728880;
	/** From the player to the moon: far off, between the tree on the left and the house in the middle. */
	private static final Vector3f MOON = new Vector3f(-0.1F, 0.215F, -1).mul(2000);

	private static @Nullable Supplier<PlayerSkin> skin;
	private static float driftX;
	private static float driftY;
	private static float close;
	private static float aside;
	private static long last;
	private static long sceneSince;

	private Backdrop() {
	}

	/** Takes the place of the game's panorama, which the game itself blurs for most screens. */
	public static void behindScreen(GuiGraphicsExtractor graphics) {
		draw(new Canvas(graphics), graphics.guiWidth(), graphics.guiHeight(), 0, 0, 0);
		graphics.nextStratum();
		if (Minecraft.getInstance().gui.screen() instanceof TitleScreen) {
			blur(graphics);
		}
	}

	/** Blurs everything drawn up to the last new stratum. Allowed once a frame. */
	static void blur(GuiGraphicsExtractor graphics) {
		if (Minecraft.getInstance().options.getMenuBackgroundBlurriness() >= 1) {
			graphics.blurBeforeThisStratum();
		}
	}

	/** Returns what the village looks like from here, or null while it is still being built. */
	static @Nullable SceneState draw(Canvas c, int width, int height, float closeGoal, float asideGoal, float turned) {
		long now = Util.getMillis();
		float seconds = Math.min(0.1F, (now - last) / 1000.0F);
		last = now;
		driftX = ease(driftX, Math.clamp(c.mouseX() / c.width * 2 - 1, -1, 1), seconds, 3);
		driftY = ease(driftY, Math.clamp(c.mouseY() / c.height * 2 - 1, -1, 1), seconds, 3);
		close = ease(close, closeGoal, seconds, 5);
		aside = ease(aside, asideGoal, seconds, 5);

		Look wanted = Look.now();
		boolean ready = SceneRenderer.INSTANCE.ready(wanted);
		Look look = ready ? SceneRenderer.INSTANCE.shown() : wanted;
		SceneState view = scene(width, height, turned);
		Vector3f moon = SceneRenderer.playerFeet().add(MOON);
		Night.sky(c, look, SceneRenderer.project(view, moon.x, moon.y, moon.z, c.width / c.height), -driftX * 14, -driftY * 8);
		SceneState scene = null;
		if (ready) {
			if (sceneSince == 0) {
				sceneSince = now;
			}
			scene = view;
			c.graphics.guiRenderState.addPicturesInPictureState(scene);
			float veil = 1 - (now - sceneSince) / 700.0F;
			if (veil > 0) {
				c.fill(0, c.height * 0.3F, c.width, c.height * 0.7F + 1, Palette.fade(look.night(), veil));
			}
		} else {
			sceneSince = 0;
		}
		Night.air(c, look, -driftX * 40, -driftY * 20);
		c.gradient(0, 0, c.width, 130, 0xCC0C0919, 0x000C0919);
		c.gradient(0, c.height - 260, c.width, 261, 0x000C0919, 0xB30C0919);
		return scene;
	}

	private static float ease(float value, float goal, float seconds, float speed) {
		return value + (goal - value) * (1 - (float) Math.exp(-seconds * speed));
	}

	private static SceneState scene(int width, int height, float turned) {
		Vector3f feet = SceneRenderer.playerFeet();
		float distance = 13.5F - 8.2F * close;
		float sideways = 1.6F * driftX + aside * (0.45F + 1.6F * (1 - close));
		Vector3f target = new Vector3f(
			feet.x + aside * (3.6F - 2.1F * close), feet.y + 2.35F - 1.3F * close, feet.z);
		Vector3f eye = new Vector3f(
			feet.x + sideways, feet.y + 3.7F - 2.2F * close - driftY * 0.5F, feet.z + distance);
		Matrix4f view = new Matrix4f().lookAt(eye, target, new Vector3f(0, 1, 0));

		Minecraft minecraft = Minecraft.getInstance();
		if (skin == null) {
			skin = minecraft.getSkinManager().createLookup(minecraft.getGameProfile(), false);
		}
		AvatarRenderState player = new AvatarRenderState();
		player.skin = skin.get();
		player.ageInTicks = Util.getMillis() / 50.0F;
		player.bodyRot = turned + 14;
		player.yRot = Math.clamp(-driftX * 38 - 8, -50, 50);
		player.xRot = driftY * 16 + 4;
		player.lightCoords = FULL_LIGHT;
		player.mainArm = minecraft.options.mainHand().get();
		player.showHat = minecraft.options.isModelPartEnabled(PlayerModelPart.HAT);
		player.showJacket = minecraft.options.isModelPartEnabled(PlayerModelPart.JACKET);
		player.showLeftPants = minecraft.options.isModelPartEnabled(PlayerModelPart.LEFT_PANTS_LEG);
		player.showRightPants = minecraft.options.isModelPartEnabled(PlayerModelPart.RIGHT_PANTS_LEG);
		player.showLeftSleeve = minecraft.options.isModelPartEnabled(PlayerModelPart.LEFT_SLEEVE);
		player.showRightSleeve = minecraft.options.isModelPartEnabled(PlayerModelPart.RIGHT_SLEEVE);
		Wardrobe.poll();
		Dressing.dress(player);
		return new SceneState(width, height, view, 46, player);
	}
}
