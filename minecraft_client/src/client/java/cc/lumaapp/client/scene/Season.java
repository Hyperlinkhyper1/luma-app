package cc.lumaapp.client.scene;

import java.time.LocalDate;
import java.time.ZoneId;
import java.util.Set;

/**
 * The time of year, which the village behind the menu follows unless the player
 * chose one. Seasons change on the first of March, June, September and December,
 * and the other way round south of the equator.
 */
public enum Season {
	WINTER(0xFF2A2450, 0xFF0C0919, new float[] {0.20F, 0.21F, 0.40F}, new float[] {0.34F, 0.38F, 0.66F}, 0xFFFFFF, 0xFFFFFF),
	SPRING(0xFF352B5C, 0xFF0E0A1F, new float[] {0.34F, 0.33F, 0.46F}, new float[] {0.74F, 0.72F, 0.92F}, 0x8FD062, 0x5C95F0),
	SUMMER(0xFF1F3158, 0xFF080D1F, new float[] {0.30F, 0.36F, 0.46F}, new float[] {0.70F, 0.80F, 0.92F}, 0x74BF4B, 0x4C9BEA),
	AUTUMN(0xFF3B2748, 0xFF130A18, new float[] {0.36F, 0.29F, 0.38F}, new float[] {0.82F, 0.66F, 0.72F}, 0xB29D4B, 0x5A7FC4);

	/** Zones south of the equator with a summer and a winter; the zone data itself has no latitudes. */
	private static final Set<String> SOUTHERN = Set.of(
		"Africa/Gaborone", "Africa/Harare", "Africa/Johannesburg", "Africa/Maputo", "Africa/Maseru", "Africa/Mbabane", "Africa/Windhoek",
		"America/Asuncion", "America/Buenos_Aires", "America/Campo_Grande", "America/Catamarca", "America/Cordoba", "America/Coyhaique",
		"America/Cuiaba", "America/Jujuy", "America/Mendoza", "America/Montevideo", "America/Punta_Arenas", "America/Rosario",
		"America/Santiago", "America/Sao_Paulo", "Atlantic/South_Georgia", "Atlantic/Stanley", "Brazil/East", "NZ", "NZ-CHAT",
		"Pacific/Auckland", "Pacific/Chatham", "Pacific/Easter", "Pacific/Norfolk");
	private static final String[] SOUTHERN_REGIONS = {"America/Argentina/", "Antarctica/", "Australia/", "Chile/"};

	/** The clear sky at the horizon and at the top. */
	final int night;
	final int zenith;
	final float[] skyLight;
	final float[] moonLight;
	final int grass;
	final int water;

	Season(int night, int zenith, float[] skyLight, float[] moonLight, int grass, int water) {
		this.night = night;
		this.zenith = zenith;
		this.skyLight = skyLight;
		this.moonLight = moonLight;
		this.grass = grass;
		this.water = water;
	}

	public static Season outside() {
		return at(LocalDate.now(), ZoneId.systemDefault());
	}

	public static Season at(LocalDate day, ZoneId zone) {
		int quarter = day.getMonthValue() % 12 / 3;
		return values()[isSouthern(zone.getId()) ? (quarter + 2) % 4 : quarter];
	}

	private static boolean isSouthern(String zone) {
		for (String region : SOUTHERN_REGIONS) {
			if (zone.startsWith(region)) {
				return true;
			}
		}
		return SOUTHERN.contains(zone);
	}
}
