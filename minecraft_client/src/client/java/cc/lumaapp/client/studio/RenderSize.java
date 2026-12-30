package cc.lumaapp.client.studio;

/** How large a picture from the studio is. */
public enum RenderSize {
	FULL_HD("1080p", 1920, 1080),
	QUAD_HD("1440p", 2560, 1440),
	ULTRA_HD("4K", 3840, 2160),
	EIGHT_K("8K", 7680, 4320),
	TWELVE_K("12K", 11520, 6480),
	SIXTEEN_K("16K", 15360, 8640);

	/** What a graphics card with 8 GB draws in one go: a shader pack takes many times the memory of the game itself. */
	private static final long PLAIN = 7680L * 4320;
	private static final long WITH_SHADERS = 5120L * 2880;

	public final String label;
	public final int width;
	public final int height;

	RenderSize(String label, int width, int height) {
		this.label = label;
		this.width = width;
		this.height = height;
	}

	/** In how many frames across, and as many down, the picture is drawn. */
	int grid(boolean shaders, int longest) {
		for (int grid = 1; ; grid++) {
			if (width % grid == 0 && height % grid == 0 && width / grid <= longest
				&& (long) (width / grid) * (height / grid) <= (shaders ? WITH_SHADERS : PLAIN)) {
				return grid;
			}
		}
	}
}
