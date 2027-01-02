package cc.lumaapp.client.media;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.hud.HudModule;
import cc.lumaapp.client.hud.SongPlayer;
import cc.lumaapp.client.menu.ClientSettingsScreen;
import cc.lumaapp.client.menu.LumaTitleScreen;
import com.mojang.blaze3d.platform.InputConstants;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.UncheckedIOException;
import javax.imageio.ImageIO;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;
import net.minecraft.client.gui.screens.ChatScreen;

/** The song that is playing, on the menu's card and in the overlay, with songs made up here. */
public final class SongTest {
	private static final byte[] NO_COVER = {};

	private SongTest() {
	}

	private static Track song(String title, String artist, boolean playing, long duration, byte[] cover) {
		return new Track(title, artist, "Spotify", playing, 46_000, duration, System.currentTimeMillis(), true, true, cover);
	}

	private static byte[] cover() {
		BufferedImage picture = new BufferedImage(300, 200, BufferedImage.TYPE_INT_RGB);
		for (int y = 0; y < 200; y++) {
			for (int x = 0; x < 300; x++) {
				picture.setRGB(x, y, (x / 20 + y / 20) % 2 == 0 ? 0xC8BE96 : 0x7A5A3A);
			}
		}
		try (ByteArrayOutputStream out = new ByteArrayOutputStream()) {
			ImageIO.write(picture, "png", out);
			return Covers.small(out.toByteArray());
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
	}

	public static void fromMenu(ClientGameTestContext context) {
		context.runOnClient(client -> {
			((LumaTitleScreen) client.gui.screen()).showTab(0);
			NowPlaying.pretend(song("Quiet Harbour", "The Lanterns", true, 193_000, cover()));
		});
		context.waitTicks(20);
		context.takeScreenshot("song-menu");
		context.runOnClient(client -> NowPlaying.pretend(null));
	}

	public static void inWorld(ClientGameTestContext context) {
		context.runOnClient(client -> {
			ClientConfig.get().hud.clear();
			if (HudModule.SONG.placement().on) {
				throw new AssertionError("The song shows before the player asked for it");
			}
			HudModule.SONG.placement().on = true;
		});
		byte[] cover = cover();
		show(context, "song", song("Quiet Harbour", "The Lanterns", true, 193_000, cover));
		show(context, "song-paused", song("Quiet Harbour", "The Lanterns", false, 193_000, cover));
		show(context, "song-long", song("A title that is much too long to fit on the card in one piece",
			"An artist with an equally long name that runs on", true, 4_000_000, NO_COVER));
		show(context, "song-live", song("夜の港", "ランタン", true, 0, cover));
		press(context, song("Quiet Harbour", "The Lanterns", true, 193_000, cover));
		context.runOnClient(client -> {
			NowPlaying.pretend(null);
			client.gui.setScreen(new ClientSettingsScreen(null));
		});
		context.waitTicks(20);
		context.takeScreenshot("song-editor");
		context.runOnClient(client -> {
			client.gui.setScreen(null);
			ClientConfig.get().hud.clear();
		});
		context.waitTicks(5);
	}

	/** With the chat open the mouse is free, so the buttons of the song work. */
	private static void press(ClientGameTestContext context, Track track) {
		context.runOnClient(client -> {
			NowPlaying.pretend(track);
			client.gui.setScreen(new ChatScreen("", false));
		});
		context.waitTicks(5);
		float[] toggle = context.computeOnClient(client -> SongPlayer.middleOfToggle());
		context.getInput().setCursorPos(toggle[0], toggle[1]);
		context.waitTicks(3);
		context.takeScreenshot("song-chat");
		context.getInput().pressMouse(InputConstants.MOUSE_BUTTON_LEFT);
		context.waitTicks(2);
		context.runOnClient(client -> {
			if (NowPlaying.told() != WindowsMedia.Command.TOGGLE) {
				throw new AssertionError("The play button of the overlay did nothing");
			}
			client.gui.setScreen(null);
		});
	}

	private static void show(ClientGameTestContext context, String name, Track track) {
		context.runOnClient(client -> {
			NowPlaying.pretend(track);
			if (!HudModule.SONG.hasContent()) {
				throw new AssertionError("The overlay has no song to show");
			}
		});
		context.waitTicks(10);
		context.takeScreenshot(name);
	}
}
