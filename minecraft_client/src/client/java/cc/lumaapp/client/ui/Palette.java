package cc.lumaapp.client.ui;

/** luma's own dark palette, the same values as LumaPalette in the app. */
public final class Palette {
	public static final int BACKGROUND = 0xFF17141F;
	public static final int PANEL = 0xD917141F;
	public static final int SURFACE = 0xFF1E1B28;
	public static final int SURFACE_HOVER = 0xFF272232;
	public static final int BORDER = 0xFF3A3450;
	public static final int ACCENT = 0xFFB49DF5;
	public static final int ACCENT_HOVER = 0xFFC6B4F8;
	public static final int ACCENT_SUBTLE = 0x33B49DF5;
	public static final int ON_ACCENT = 0xFF1A1526;
	public static final int TEXT = 0xFFECEAF4;
	public static final int TEXT_SECONDARY = 0xFFB6B0C9;
	public static final int TEXT_MUTED = 0xFF8F88A3;
	public static final int SUCCESS = 0xFF57D9A3;
	public static final int DANGER = 0xFFFF6B81;
	public static final int WARNING = 0xFFFFC15E;

	private Palette() {
	}

	public static int mix(int from, int to, float amount) {
		float t = Math.clamp(amount, 0.0F, 1.0F);
		int result = 0;
		for (int shift = 0; shift <= 24; shift += 8) {
			int a = from >>> shift & 0xFF;
			int b = to >>> shift & 0xFF;
			result |= Math.round(a + (b - a) * t) << shift;
		}
		return result;
	}

	public static int fade(int color, float alpha) {
		int a = Math.round((color >>> 24) * Math.clamp(alpha, 0.0F, 1.0F));
		return a << 24 | color & 0xFFFFFF;
	}
}
