package cc.lumaapp.client.screenshot;

/** How large the player's screenshots are, whatever the size of the window. */
public enum ScreenshotSize {
	WINDOW("", 0, 0),
	DOUBLE("", 0, 0),
	FULL_HD("1080p", 1920, 1080),
	QUAD_HD("1440p", 2560, 1440),
	ULTRA_HD("4K", 3840, 2160),
	FIVE_K("5K", 5120, 2880),
	EIGHT_K("8K", 7680, 4320);

	/** What the size is called everywhere; empty for the ones that go by the window. */
	public final String label;
	private final int width;
	private final int height;

	ScreenshotSize(String label, int width, int height) {
		this.label = label;
		this.width = width;
		this.height = height;
	}

	public record Pixels(int width, int height) {
		/** The same shape, small enough for a graphics card that takes no side longer than this. */
		Pixels within(int longest) {
			float shrink = Math.min(1, longest / (float) Math.max(width, height));
			return shrink == 1 ? this
				: new Pixels(Math.clamp(Math.round(width * shrink), 1, longest), Math.clamp(Math.round(height * shrink), 1, longest));
		}
	}

	public Pixels of(int windowWidth, int windowHeight) {
		return switch (this) {
			case WINDOW -> new Pixels(windowWidth, windowHeight);
			case DOUBLE -> new Pixels(windowWidth * 2, windowHeight * 2);
			default -> new Pixels(width, height);
		};
	}
}
