package cc.lumaapp.client.scene;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.ui.Palette;

/** The season and the weather the village is shown in. */
public record Look(Season season, Weather weather) {
	/** What the player chose, or else the season outside. */
	public static Look now() {
		ClientConfig config = ClientConfig.get();
		return new Look(config.season != null ? config.season : Season.outside(), config.weather);
	}

	/** What the far blocks fade into, which is the sky at the horizon. */
	public int night() {
		return Palette.mix(season.night, weather.haze, weather.cover);
	}

	public int zenith() {
		return Palette.mix(season.zenith, weather.haze, weather.cover * 0.6F);
	}

	float skyLight(int channel) {
		return season.skyLight[channel] * weather.skyLight;
	}

	float moonLight(int channel) {
		return season.moonLight[channel] * weather.moonLight;
	}
}
