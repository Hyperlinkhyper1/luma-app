package cc.lumaapp.client.media;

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
}
