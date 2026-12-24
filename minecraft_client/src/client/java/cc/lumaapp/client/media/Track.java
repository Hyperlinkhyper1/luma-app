package cc.lumaapp.client.media;

import java.util.Locale;

/** What is playing on this computer. {@code artwork} is an encoded picture, or empty. */
public record Track(
	String title,
	String artist,
	String app,
	boolean playing,
	long positionMs,
	long durationMs,
	long readAtMs,
	boolean canSkipBack,
	boolean canSkipAhead,
	byte[] artwork
) {
	/** Where the song is now, counting on from when it was read. */
	public long positionNow() {
		long now = playing ? positionMs + System.currentTimeMillis() - readAtMs : positionMs;
		return durationMs > 0 ? Math.clamp(now, 0, durationMs) : Math.max(0, now);
	}

	/** Who made it, and the app it plays in. */
	public String by() {
		return app.isEmpty() ? artist : artist.isEmpty() ? app : artist + " · " + app;
	}

	public static String clock(long millis) {
		long seconds = millis / 1000;
		return seconds >= 3600
			? String.format(Locale.ROOT, "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
			: String.format(Locale.ROOT, "%d:%02d", seconds / 60, seconds % 60);
	}
}
