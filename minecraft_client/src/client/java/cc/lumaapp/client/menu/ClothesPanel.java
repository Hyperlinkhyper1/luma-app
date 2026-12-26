package cc.lumaapp.client.menu;

import cc.lumaapp.client.mc.Texture;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import cc.lumaapp.client.wardrobe.Cosmetic;
import cc.lumaapp.client.wardrobe.CosmeticPictures;
import cc.lumaapp.client.wardrobe.Slot;
import cc.lumaapp.client.wardrobe.Wardrobe;
import cc.lumaapp.client.wardrobe.Worn;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.function.Consumer;
import net.minecraft.client.resources.language.I18n;
import org.jspecify.annotations.Nullable;

/** The cosmetics the player owns, to put on, take off and recolour. Buying them happens in the launcher. */
final class ClothesPanel {
	private static final int COLUMNS = 3;
	private static final float GAP = 12;
	private static final float TILE = 172;
	private static final float HEADING = 38;

	private final Ui ui;
	private final Consumer<Slot> onWorn;
	private final CosmeticPictures pictures = new CosmeticPictures();
	private final Scroller scroller = new Scroller("clothes");
	/** The colour something was last seen in, for when it is taken off. */
	private final Map<String, String> picked = new HashMap<>();
	/** Null shows every place. */
	private @Nullable Slot place;

	ClothesPanel(Ui ui, Consumer<Slot> onWorn) {
		this.ui = ui;
		this.onWorn = onWorn;
	}

	private static String t(String key) {
		return I18n.get("luma_client.wardrobe." + key);
	}

	void scroll(float by) {
		scroller.by(by);
	}

	void close() {
		pictures.close();
	}

	void draw(Canvas c, float x, float y, float w, float h) {
		pictures.nextFrame();
		List<Cosmetic> all = Wardrobe.choices();
		if (all.isEmpty()) {
			c.icon(Icon.WARDROBE, x + w / 2, y + h / 2 - 46, 48, Palette.TEXT_MUTED);
			c.centered(Face.MEDIUM, 19, t("none"), x + w / 2, y + h / 2, Palette.TEXT);
			c.centered(Face.REGULAR, 16, c.fit(Face.REGULAR, 16, t("hint"), w), x + w / 2, y + h / 2 + 28, Palette.TEXT_SECONDARY);
			return;
		}
		List<@Nullable Slot> places = new ArrayList<>();
		places.add(null);
		for (Slot slot : Slot.values()) {
			if (all.stream().anyMatch(cosmetic -> cosmetic.slot == slot)) {
				places.add(slot);
			}
		}
		if (!places.contains(place)) {
			place = null;
		}
		String shown = place == null ? t("all") : t("slot." + place.id());
		ui.choice("clothes place", shown, shown, x, y + 19, w, step -> {
			place = places.get(Math.floorMod(places.indexOf(place) + step, places.size()));
			scroller.top();
		});

		float top = y + 52;
		float room = h - 52 - 32;
		float content = 0;
		for (Slot slot : places) {
			if (slot != null && (place == null || place == slot)) {
				long count = all.stream().filter(cosmetic -> cosmetic.slot == slot).count();
				content += (place == null ? HEADING : 0) + (count + COLUMNS - 1) / COLUMNS * (TILE + GAP);
			}
		}
		float at = scroller.draw(ui, x + w + 11, top, room, content - GAP);
		float tile = (w - (COLUMNS - 1) * GAP) / COLUMNS;
		ui.clip(x - 2, top, w + 4, room, () -> {
			float line = top - at;
			for (Slot slot : places) {
				if (slot == null || place != null && place != slot) {
					continue;
				}
				if (place == null) {
					c.text(Face.MEDIUM, 17, t("slot." + slot.id()), x + 2, line + 16, Palette.TEXT);
					line += HEADING;
				}
				Worn worn = Wardrobe.wornOn(slot);
				int column = 0;
				for (Cosmetic cosmetic : all) {
					if (cosmetic.slot != slot) {
						continue;
					}
					if (column == COLUMNS) {
						column = 0;
						line += TILE + GAP;
					}
					if (line + TILE > top && line < top + room) {
						tile(c, cosmetic, worn != null && worn.cosmetic() == cosmetic ? worn : null, x + column * (tile + GAP), line, tile);
					}
					column++;
				}
				line += TILE + GAP;
			}
		});
		c.text(Face.REGULAR, 15, c.fit(Face.REGULAR, 15, t("hint"), w), x + 4, y + h - 8, Palette.TEXT_MUTED);
	}

	private void tile(Canvas c, Cosmetic cosmetic, @Nullable Worn worn, float x, float y, float w) {
		String variant = worn != null ? worn.variant() : picked.getOrDefault(cosmetic.id, cosmetic.variants.getFirst());
		String name = cosmetic.name();
		float hover = ui.area("wear " + cosmetic.id, name, x, y, w, TILE, () -> {
			if (worn != null) {
				picked.put(cosmetic.id, variant);
				Wardrobe.takeOff(cosmetic.slot);
			} else {
				wear(cosmetic, variant);
			}
		});
		float on = ui.ease("worn " + cosmetic.id, worn != null ? 1 : 0, 18);
		c.rounded(x, y, w, TILE, 14, Palette.mix(Palette.mix(0x12FFFFFF, 0x26FFFFFF, hover), 0x33B49DF5, on));
		Texture picture = pictures.of(cosmetic, variant, worn != null ? worn.offset() : 0);
		if (picture != null) {
			float high = 110;
			float wide = Math.min(w - 4, high * 4 / 3);
			c.image(picture, x + (w - wide) / 2, y + 4, wide, wide * 3 / 4);
		}
		c.outline(x, y, w, TILE, 14, 2, Palette.fade(Palette.ACCENT, on));
		if (worn != null) {
			c.rounded(x + w - 30, y + 8, 22, 22, 11, Palette.ACCENT);
			c.icon(Icon.CHECK, x + w - 19, y + 19, 16, Palette.ON_ACCENT);
		}
		c.centered(Face.MEDIUM, 15, c.fit(Face.MEDIUM, 15, name, w - 16), x + w / 2, y + 130, Palette.TEXT);
		swatches(c, cosmetic, variant, x + w / 2, y + 153);
		if (worn != null && cosmetic.slot == Slot.GLOVES) {
			hands(c, worn, x + w / 2, y + 102, w - 16);
		} else if (worn != null && cosmetic.movable()) {
			faceHeight(c, worn, x + w / 2, y + 102, w - 16);
		}
	}

	private void wear(Cosmetic cosmetic, String variant) {
		picked.put(cosmetic.id, variant);
		Wardrobe.wear(cosmetic, variant);
		onWorn.accept(cosmetic.slot);
	}

	private void swatches(Canvas c, Cosmetic cosmetic, String shown, float centerX, float middleY) {
		int count = cosmetic.variants.size();
		if (count < 2) {
			return;
		}
		float step = 26;
		float x = centerX - (count - 1) * step / 2;
		for (int i = 0; i < count; i++) {
			String variant = cosmetic.variants.get(i);
			float hover = ui.area("color " + cosmetic.id + " " + variant, cosmetic.name() + " " + (i + 1), x - 12, middleY - 12, 24, 24,
				() -> wear(cosmetic, variant));
			c.rounded(x - 8, middleY - 8, 16, 16, 5, cosmetic.swatches.get(i));
			c.outline(x - 11, middleY - 11, 22, 22, 7, 1.5F,
				variant.equals(shown) ? Palette.TEXT : Palette.mix(0x33ECEAF4, 0xB3ECEAF4, hover));
			x += step;
		}
	}

	private void hands(Canvas c, Worn gloves, float centerX, float middleY, float most) {
		String label = c.fit(Face.MEDIUM, 13, t("hands." + gloves.hands()), most - 20);
		float w = c.textWidth(Face.MEDIUM, 13, label) + 20;
		float hover = ui.area("hands", label, centerX - w / 2, middleY - 12, w, 24, () -> Wardrobe.nextHand(gloves));
		c.rounded(centerX - w / 2, middleY - 12, w, 24, 9, Palette.mix(0xE6272232, 0xFF3A3450, hover));
		c.centered(Face.MEDIUM, 13, label, centerX, middleY, Palette.TEXT);
	}

	private void faceHeight(Canvas c, Worn item, float centerX, float middleY, float most) {
		float offset = item.offset();
		float[] range = item.cosmetic().shift;
		if (range == null) {
			return;
		}
		float w = Math.min(most, 92);
		float left = centerX - w / 2;
		float top = middleY - 12;
		// Keep clicks on disabled controls from falling through and taking the item off.
		ui.area("face bar", item.cosmetic().name(), left, top, w, 24, () -> {
		});
		c.rounded(left, top, w, 24, 9, 0xE6272232);
		boolean canDown = offset > range[0] + 1e-4F;
		boolean canUp = offset < range[1] - 1e-4F;
		float downHover = canDown ? ui.area("face down", t("move_down"), left, top, 26, 24,
			() -> Wardrobe.moveFace(item, -Wardrobe.FACE_STEP)) : 0;
		c.rounded(left, top, 26, 24, 9, Palette.fade(0xFF3A3450, downHover));
		c.icon(Icon.DOWN, left + 13, middleY, 15, canDown ? Palette.TEXT : Palette.TEXT_MUTED);
		String label = offsetLabel(offset);
		float resetHover = offset != 0 ? ui.area("face reset", t("reset_position"), left + 26, top, w - 52, 24,
			() -> Wardrobe.resetFace(item)) : 0;
		if (resetHover > 0) {
			c.rounded(left + 26, top, w - 52, 24, 6, Palette.fade(0xFF3A3450, resetHover));
		}
		c.centered(Face.MEDIUM, 12, label, centerX, middleY, offset != 0 ? Palette.TEXT : Palette.TEXT_SECONDARY);
		float upHover = canUp ? ui.area("face up", t("move_up"), left + w - 26, top, 26, 24,
			() -> Wardrobe.moveFace(item, Wardrobe.FACE_STEP)) : 0;
		c.rounded(left + w - 26, top, 26, 24, 9, Palette.fade(0xFF3A3450, upHover));
		c.icon(Icon.UP, left + w - 13, middleY, 15, canUp ? Palette.TEXT : Palette.TEXT_MUTED);
	}

	private static String offsetLabel(float offset) {
		if (offset == 0) {
			return "0";
		}
		float size = Math.abs(offset);
		String magnitude = size == (int) size ? Integer.toString((int) size) : String.format(java.util.Locale.ROOT, "%.1f", size);
		return (offset > 0 ? "+" : "-") + magnitude;
	}
}
