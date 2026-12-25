package cc.lumaapp.client.wardrobe;

import java.util.Locale;

/** Where a cosmetic is worn. An outfit has at most one for each place. */
public enum Slot {
	HAT,
	FACE,
	NECK,
	TOP,
	BELT,
	BOTTOM,
	BOOTS,
	GLOVES,
	CAPE,
	BACK,
	WINGS,
	TAIL,
	SHOULDER,
	PET,
	AURA;

	/** What files and the server call it. */
	public String id() {
		return name().toLowerCase(Locale.ROOT);
	}

	/** Hangs where Minecraft's own cape and elytra are. */
	boolean onBack() {
		return this == CAPE || this == BACK || this == WINGS;
	}

	/** Shows best from behind. */
	public boolean behind() {
		return onBack() || this == TAIL;
	}
}
