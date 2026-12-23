package cc.lumaapp.client.scene;

/** The weather over the village behind the menu. */
public enum Weather {
	/** A clear night, with in the air what belongs to the season. */
	SEASON(0xFF000000, 0, 1, 1, 1),
	CLEAR(0xFF000000, 0, 1, 1, 1),
	RAIN(0xFF2A3046, 0.85F, 0.3F, 1.3F, 0.92F),
	STORM(0xFF1E2233, 0.95F, 0.15F, 1.15F, 0.88F),
	SNOW(0xFF3E435E, 0.75F, 0.5F, 1.35F, 0.85F),
	FOG(0xFF50556F, 0.85F, 0.35F, 1.4F, 0.72F);

	/** The colour the sky turns to, and how far: 0 is a clear sky, 1 is covered all over. */
	final int haze;
	public final float cover;
	/** What is left of the moonlight, and of the light from the whole sky. */
	final float moonLight;
	final float skyLight;
	/** How far you can see, as a share of a clear night. */
	final float sight;

	Weather(int haze, float cover, float moonLight, float skyLight, float sight) {
		this.haze = haze;
		this.cover = cover;
		this.moonLight = moonLight;
		this.skyLight = skyLight;
		this.sight = sight;
	}
}
