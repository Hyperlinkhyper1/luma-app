package cc.lumaapp.client.menu;

import cc.lumaapp.client.mc.Texture;
import cc.lumaapp.client.scene.Shop;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import cc.lumaapp.client.wardrobe.Catalogue;
import cc.lumaapp.client.wardrobe.Cosmetic;
import cc.lumaapp.client.wardrobe.CosmeticPictures;
import cc.lumaapp.client.wardrobe.LuminaShop;
import cc.lumaapp.client.wardrobe.Slot;
import cc.lumaapp.client.wardrobe.Wardrobe;
import cc.lumaapp.client.wardrobe.Worn;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import net.minecraft.client.resources.language.I18n;
import org.jspecify.annotations.Nullable;

/**
 * Everything a shop sells for one place of the outfit. What the player does
 * not own yet goes on to try; what they own goes on for good.
 */
final class ShopPanel {
	static final float WIDTH = 560;
	static final int COIN = 0xFFD9CCFF;
	private static final int COLUMNS = 3;
	private static final float GAP = 12;
	private static final float TILE = 190;

	/** What the panel asks of the shop it is in. */
	interface Counter {
		/** What is being tried on in a place, or null. */
		@Nullable Worn tried(Slot slot);

		void tryOn(Cosmetic cosmetic, String variant);

		void putBack(Slot slot);

		/** Turns the player to the side this is seen from. */
		void show(Slot slot);

		void buy(Cosmetic cosmetic, String variant, int price);

		boolean buying();

		void close();
	}

	private final Ui ui;
	private final Shop shop;
	private final Counter counter;
	private final CosmeticPictures pictures = new CosmeticPictures();
	private final Scroller scroller = new Scroller("shop");
	private final Map<String, String> picked = new HashMap<>();
	private Slot slot;
	private @Nullable Cosmetic selected;

	ShopPanel(Ui ui, Shop shop, Counter counter) {
		this.ui = ui;
		this.shop = shop;
		this.counter = counter;
		this.slot = shop.slots.getFirst();
	}

	private static String t(String key, Object... values) {
		return I18n.get("luma_client.shop." + key, values);
	}

	static List<Cosmetic> sold(Slot slot) {
		return Catalogue.get().cosmetics.values().stream().filter(cosmetic -> cosmetic.slot == slot).toList();
	}

	/** Opens at a place, with one thing in it picked out. */
	void show(Cosmetic cosmetic) {
		slot = cosmetic.slot;
		selected = cosmetic;
		int row = sold(slot).indexOf(cosmetic) / COLUMNS;
		scroller.top();
		scroller.by(row * (TILE + GAP));
	}

	void scroll(float by) {
		scroller.by(by);
	}

	void close() {
		pictures.close();
	}

	private void turnTo(int step) {
		slot = shop.slots.get(Math.floorMod(shop.slots.indexOf(slot) + step, shop.slots.size()));
		Worn tried = counter.tried(slot);
		selected = tried == null ? null : tried.cosmetic();
		scroller.top();
		counter.show(slot);
	}

	void draw(Canvas c, float x, float y, float w, float h) {
		pictures.nextFrame();
		c.panel(x, y, w, h, 20);
		float inner = w - 48;
		String place = I18n.get("luma_client.wardrobe.slot." + slot.id());
		ui.choice("shop place", place, place, x + 24, y + 43, inner - 52, this::turnTo);
		ui.iconButton("shop close", Icon.CLOSE, I18n.get("gui.back"), x + w - 44, y + 43, counter::close);

		float footer = selected == null ? 0 : 100;
		float top = y + 78;
		float room = h - 78 - 16 - footer;
		List<Cosmetic> all = sold(slot);
		int rows = (all.size() + COLUMNS - 1) / COLUMNS;
		float at = scroller.draw(ui, x + w - 13, top, room, rows * (TILE + GAP) - GAP);
		float tile = (inner - (COLUMNS - 1) * GAP) / COLUMNS;
		ui.clip(x + 22, top, inner + 4, room, () -> {
			for (int i = 0; i < all.size(); i++) {
				float line = top + i / COLUMNS * (TILE + GAP) - at;
				if (line + TILE > top && line < top + room) {
					tile(c, all.get(i), x + 24 + i % COLUMNS * (tile + GAP), line, tile);
				}
			}
		});
		if (selected != null) {
			footer(c, selected, x + 24, y + h - footer - 4, inner);
		}
	}

	/** What is on the player in this place because of {@code cosmetic}: tried, or their own. */
	private @Nullable Worn on(Cosmetic cosmetic) {
		Worn worn = counter.tried(cosmetic.slot);
		if (worn == null) {
			worn = Wardrobe.wornOn(cosmetic.slot);
		}
		return worn != null && worn.cosmetic() == cosmetic ? worn : null;
	}

	private String variantOf(Cosmetic cosmetic) {
		Worn worn = on(cosmetic);
		return worn != null ? worn.variant() : picked.getOrDefault(cosmetic.id, cosmetic.variants.getFirst());
	}

	private void press(Cosmetic cosmetic, String variant, boolean takesOff) {
		boolean tried = counter.tried(cosmetic.slot) != null && on(cosmetic) != null;
		picked.put(cosmetic.id, variant);
		if (takesOff && selected == cosmetic && on(cosmetic) != null) {
			if (tried) {
				counter.putBack(cosmetic.slot);
			} else {
				Wardrobe.takeOff(cosmetic.slot);
			}
			selected = null;
			return;
		}
		selected = cosmetic;
		if (Wardrobe.owns(cosmetic)) {
			counter.putBack(cosmetic.slot);
			Wardrobe.wear(cosmetic, variant);
			counter.show(cosmetic.slot);
		} else {
			counter.tryOn(cosmetic, variant);
		}
	}

	private void tile(Canvas c, Cosmetic cosmetic, float x, float y, float w) {
		Worn worn = on(cosmetic);
		String variant = variantOf(cosmetic);
		float hover = ui.area("sell " + cosmetic.id, cosmetic.name(), x, y, w, TILE, () -> press(cosmetic, variant, true));
		float on = ui.ease("sold " + cosmetic.id, worn != null || selected == cosmetic ? 1 : 0, 18);
		c.rounded(x, y, w, TILE, 14, Palette.mix(Palette.mix(0x12FFFFFF, 0x26FFFFFF, hover), 0x33B49DF5, on));
		Texture picture = pictures.of(cosmetic, variant, 0);
		if (picture != null) {
			float wide = Math.min(w - 4, 147);
			c.image(picture, x + (w - wide) / 2, y + 4, wide, wide * 3 / 4);
		}
		c.outline(x, y, w, TILE, 14, 2, Palette.fade(Palette.ACCENT, on));
		c.centered(Face.MEDIUM, 15, c.fit(Face.MEDIUM, 15, cosmetic.name(), w - 16), x + w / 2, y + 128, Palette.TEXT);
		swatches(c, cosmetic, variant, x + w / 2, y + 149);
		LuminaShop.Wallet wallet = LuminaShop.wallet();
		Integer price = wallet == null ? null : wallet.priceOf(cosmetic);
		if (Wardrobe.owns(cosmetic)) {
			c.centered(Face.MEDIUM, 14, t("yours"), x + w / 2, y + 172, Palette.SUCCESS);
		} else if (price != null) {
			price(c, price, x + w / 2, y + 172, 14, Palette.TEXT_SECONDARY);
		}
	}

	/** An amount of Lumina with its moon, in the middle of {@code centerX}. */
	static void price(Canvas c, int amount, float centerX, float middleY, float size, int color) {
		String text = LumaTitleScreen.number(amount);
		float w = c.textWidth(Face.MEDIUM, size, text) + size * 1.45F;
		float x = centerX - w / 2;
		c.crescent(x + size * 0.5F, middleY, size * 0.52F, COIN);
		c.text(Face.MEDIUM, size, text, x + size * 1.45F, middleY, color);
	}

	private void swatches(Canvas c, Cosmetic cosmetic, String shown, float centerX, float middleY) {
		int count = cosmetic.variants.size();
		if (count < 2) {
			return;
		}
		float step = 24;
		float x = centerX - (count - 1) * step / 2;
		for (int i = 0; i < count; i++) {
			String variant = cosmetic.variants.get(i);
			float hover = ui.area("shade " + cosmetic.id + " " + variant, cosmetic.name() + " " + (i + 1), x - 11, middleY - 11, 22, 22,
				() -> press(cosmetic, variant, false));
			c.rounded(x - 7, middleY - 7, 14, 14, 5, cosmetic.swatches.get(i));
			c.outline(x - 10, middleY - 10, 20, 20, 7, 1.5F,
				variant.equals(shown) ? Palette.TEXT : Palette.mix(0x33ECEAF4, 0xB3ECEAF4, hover));
			x += step;
		}
	}

	private void footer(Canvas c, Cosmetic cosmetic, float x, float y, float w) {
		c.fill(x - 23, y, w + 46, 1, 0x26ECEAF4);
		boolean owned = Wardrobe.owns(cosmetic);
		float button = 236;
		float middle = y + 50;
		c.text(Face.BOLD, 20, c.fit(Face.BOLD, 20, cosmetic.name(), w - button - 16), x, middle - 13, Palette.TEXT);
		c.text(Face.REGULAR, 15, c.fit(Face.REGULAR, 15, t(owned ? "yours_hint" : "forever"), w - button - 16), x, middle + 13, Palette.TEXT_SECONDARY);
		float left = x + w - button;
		String variant = variantOf(cosmetic);
		if (owned) {
			boolean worn = on(cosmetic) != null;
			ui.button("shop wear", t(worn ? "take_off" : "wear"), left, middle - 24, button, 48, !worn, () -> press(cosmetic, variant, true));
			return;
		}
		LuminaShop.Wallet wallet = LuminaShop.wallet();
		Integer price = wallet == null ? null : wallet.priceOf(cosmetic);
		if (counter.buying()) {
			shut(c, t("buying"), left, middle, button);
		} else if (wallet == null || price == null) {
			shut(c, t("sign_in"), left, middle, button);
		} else if (wallet.balance() < price) {
			shut(c, t("short", LumaTitleScreen.number(price - wallet.balance())), left, middle, button);
		} else {
			ui.button("shop buy", t("buy_for", LumaTitleScreen.number(price)), left, middle - 24, button, 48, true,
				() -> counter.buy(cosmetic, variant, price));
		}
	}

	private static void shut(Canvas c, String label, float x, float middleY, float w) {
		c.rounded(x, middleY - 24, w, 48, 12, 0xFF2C2740);
		List<String> lines = c.wrap(Face.MEDIUM, 15, label, w - 20, 2);
		for (int i = 0; i < lines.size(); i++) {
			c.centered(Face.MEDIUM, 15, lines.get(i), x + w / 2, middleY + (i - (lines.size() - 1) / 2.0F) * 19, Palette.TEXT_SECONDARY);
		}
	}
}
