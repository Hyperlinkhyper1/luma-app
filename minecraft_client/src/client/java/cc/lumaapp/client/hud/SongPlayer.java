package cc.lumaapp.client.hud;

import cc.lumaapp.client.media.Artwork;
import cc.lumaapp.client.media.NowPlaying;
import cc.lumaapp.client.media.Track;
import cc.lumaapp.client.ui.Canvas;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.screens.ChatScreen;
import net.minecraft.client.resources.language.I18n;
import org.jspecify.annotations.Nullable;

/** The song that is playing, with buttons that work while the chat is open and there is a mouse to press them with. */
public final class SongPlayer {
	private static final int COVER = 32;
	private static final int COVER_BOX = COVER + 8;
	private static final int TITLE = 140;
	private static final int BUTTON = COVER_BOX - Boxes.LINE - Boxes.GAP;
	private static final int BESIDE = TITLE + Boxes.GAP + BUTTON;
	static final float WIDTH = COVER_BOX + Boxes.GAP + BESIDE;
	static final float HEIGHT = COVER_BOX;
	private static final int DIMMED = 0x66FFFFFF;
	private static final byte[] NO_COVER = {};

	private static @Nullable Runnable pointed;
	private static float @Nullable [] middleOfToggle;

	private SongPlayer() {
	}

	/** Nothing is under the mouse until this frame's player says so. */
	static void beginFrame() {
		pointed = null;
	}

	/** Presses the button under the mouse. Returns whether there was one. */
	public static boolean click() {
		if (pointed == null) {
			return false;
		}
		pointed.run();
		return true;
	}

	/** Where the play button was drawn, in window pixels; for the client's own checks. */
	public static float @Nullable [] middleOfToggle() {
		return middleOfToggle;
	}

	/** What the editor shows while nothing plays. */
	private static Track example() {
		return new Track(I18n.get("luma_client.hud.song.title"), I18n.get("luma_client.hud.song.artist"), "", true,
			46_000, 193_000, System.currentTimeMillis(), true, true, NO_COVER);
	}

	static void draw(Canvas c, float x, float y) {
		Track playing = NowPlaying.track();
		Track track = playing == null ? example() : playing;
		var cover = Artwork.CURRENT.pixels(track);
		int tint = Artwork.CURRENT.color();
		int background = Boxes.background();

		Boxes.left(c, x, y, COVER_BOX, COVER_BOX, background);
		if (cover != null) {
			c.image(cover, x + 4, y + 4, COVER, COVER);
		} else {
			PixelIcon.MUSIC.draw(c, x, y, COVER_BOX, COVER_BOX, 2, tint);
		}

		float left = x + COVER_BOX + Boxes.GAP;
		c.fill(left, y, TITLE, BUTTON, background);
		int room = TITLE - Boxes.PADDING * 2;
		c.pixelText(c.fitPixels(track.title(), room), left + Boxes.PADDING, y + 4, HudModule.tint(HudModule.WHITE));
		c.pixelText(c.fitPixels(track.by(), room), left + Boxes.PADDING, y + 15, 0xFFB8B8C0);

		float toggleX = left + TITLE + Boxes.GAP;
		middleOfToggle = new float[] {c.toPixels(toggleX + BUTTON / 2.0F), c.toPixels(y + BUTTON / 2.0F)};
		boolean onToggle = button(c, toggleX, y, BUTTON, BUTTON, true, NowPlaying::toggle);
		Boxes.box(c, toggleX, y, BUTTON, BUTTON, onToggle ? 0xFFFFFFFF : tint, false, false, true, false);
		(track.playing() ? PixelIcon.PAUSE : PixelIcon.PLAY).draw(c, toggleX, y, BUTTON, BUTTON, 2, 0xFF101014);

		float below = y + BUTTON + Boxes.GAP;
		boolean onBack = button(c, left, below, Boxes.LINE, Boxes.LINE, track.canSkipBack(), NowPlaying::previous);
		c.fill(left, below, Boxes.LINE, Boxes.LINE, background);
		PixelIcon.PREVIOUS.draw(c, left, below, Boxes.LINE, Boxes.LINE, 1, skip(track.canSkipBack(), onBack, tint));
		float end = left + BESIDE - Boxes.LINE;
		boolean onNext = button(c, end, below, Boxes.LINE, Boxes.LINE, track.canSkipAhead(), NowPlaying::next);
		Boxes.box(c, end, below, Boxes.LINE, Boxes.LINE, background, false, false, false, true);
		PixelIcon.NEXT.draw(c, end, below, Boxes.LINE, Boxes.LINE, 1, skip(track.canSkipAhead(), onNext, tint));

		float barX = left + Boxes.LINE + Boxes.GAP;
		float barWidth = end - Boxes.GAP - barX;
		c.fill(barX, below, barWidth, Boxes.LINE, background);
		progress(c, track, barX + Boxes.PADDING, below + 3, (int) barWidth - Boxes.PADDING * 2, tint);
	}

	private static void progress(Canvas c, Track track, float x, float y, int width, int tint) {
		boolean timed = track.durationMs() > 0;
		long now = track.positionNow();
		String total = timed ? Track.clock(track.durationMs()) : "";
		int side = timed ? c.pixelWidth(total.replaceAll("\\d", "0")) + 3 : 0;
		if (timed) {
			c.pixelText(Track.clock(now), x, y, HudModule.PALE);
			c.pixelText(total, x + width - c.pixelWidth(total) + 1, y, HudModule.PALE);
		}
		int count = (width - side * 2 + 1) / (Boxes.SEGMENT + 1);
		float barX = x + (float) Math.floor((width - Boxes.segmentsWidth(count)) / 2.0);
		Boxes.segments(c, barX, y, count, 7, timed ? (float) now / track.durationMs() : 0, tint);
	}

	private static int skip(boolean can, boolean under, int tint) {
		return !can ? DIMMED : under ? tint : 0xFFFFFFFF;
	}

	/** Whether the mouse is on this button, which is then the one a click presses. */
	private static boolean button(Canvas c, float x, float y, float w, float h, boolean can, Runnable action) {
		if (!can || !(Minecraft.getInstance().gui.screen() instanceof ChatScreen)) {
			return false;
		}
		float mouseX = c.mouseX();
		float mouseY = c.mouseY();
		if (mouseX < x || mouseY < y || mouseX >= x + w || mouseY >= y + h) {
			return false;
		}
		pointed = action;
		return true;
	}
}
