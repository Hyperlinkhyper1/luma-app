package cc.lumaapp.client.menu;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.studio.Capture;
import cc.lumaapp.client.studio.Capturer;
import cc.lumaapp.client.studio.Studio;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import java.io.IOException;
import java.time.Instant;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.time.format.FormatStyle;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.CompletableFuture;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.network.chat.Component;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/** The moments the player captured. One opens in the studio. */
public final class CapturesScreen extends PanelScreen {
	private static final float NARROWEST = 320;
	private static final float GAP = 16;
	private static final float LABEL = 66;
	private static final float FOOTER = 78;

	private record Shown(Capture capture, String date) {
	}

	private final ScreenshotPictures pictures = new ScreenshotPictures(720);
	private final Scroller scroll = new Scroller("captures");
	private @Nullable CompletableFuture<List<Capture>> reading;
	private List<Shown> captures = List.of();
	private @Nullable Capture opening;

	public CapturesScreen(@Nullable Screen parent) {
		super(Component.translatable("luma_client.studio.captures"), parent, SettingRow.own("studio.search"));
	}

	private static String t(String key, Object... values) {
		return I18n.get("luma_client." + key, values);
	}

	@Override
	public void added() {
		super.added();
		opening = null;
		Studio.closed();
		look();
	}

	private void look() {
		reading = Capturer.cleanUp().thenApplyAsync(done -> Capture.all(), Util.ioPool());
	}

	static DateTimeFormatter dates(Locale locale) {
		return DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT).withLocale(locale).withZone(ZoneId.systemDefault());
	}

	private void take() {
		if (reading == null || !reading.isDone()) {
			return;
		}
		Locale locale = Locale.forLanguageTag(minecraft.getLanguageManager().getSelected().replace('_', '-'));
		DateTimeFormatter format = dates(locale);
		List<Shown> found = new ArrayList<>();
		if (!reading.isCompletedExceptionally()) {
			for (Capture each : reading.join()) {
				found.add(new Shown(each, format.format(Instant.ofEpochMilli(each.takenAt)).replace('\u202f', ' ')));
			}
		}
		captures = found;
		reading = null;
	}

	@Override
	protected void content(Canvas c, float x, float y, float w, float h) {
		take();
		pictures.nextFrame();
		String query = search.query();
		List<Shown> list = query.isEmpty() ? captures : captures.stream().filter(each ->
			each.capture.place.toLowerCase(Locale.ROOT).contains(query) || each.date.toLowerCase(Locale.ROOT).contains(query)).toList();
		c.text(Face.BOLD, 25, title.getString() + "  " + list.size(), x + 28, y + 36, Palette.TEXT);
		String key = LumaClient.captureKeyName();
		c.text(Face.REGULAR, 15, c.fit(Face.REGULAR, 15, t("studio.hint", key), w - 420), x + 28, y + 64, Palette.TEXT_SECONDARY);
		search.draw(ui, x + w - 28 - 320, y + 26, 320, 44);

		float top = y + 96;
		float room = h - 96 - FOOTER;
		float wide = w - 56;
		int columns = Math.max(1, (int) ((wide + GAP) / (NARROWEST + GAP)));
		float card = (wide - GAP * (columns - 1)) / columns;
		float picture = card * 9 / 16;
		float step = picture + LABEL + GAP;
		int rows = (list.size() + columns - 1) / columns;
		float at = scroll.draw(ui, x + w - 18, top, room, rows * step);
		ui.clip(x + 24, top, wide + 8, room, () -> {
			for (int i = 0; i < list.size(); i++) {
				float cardY = top + 4 + i / columns * step - at;
				if (cardY + step > top && cardY < top + room) {
					card(c, list.get(i), x + 28 + i % columns * (card + GAP), cardY, card, picture);
				}
			}
		});
		if (list.isEmpty()) {
			c.icon(Icon.WORLD, x + w / 2, top + room / 2 - 30, 46, Palette.TEXT_MUTED);
			String message = reading != null ? t("play.loading") : t(search.isEmpty() ? "studio.none" : "options.nothing");
			c.centered(Face.REGULAR, 16, c.fit(Face.REGULAR, 16, message, wide), x + w / 2, top + room / 2 + 18, Palette.TEXT_SECONDARY);
		}
		c.fill(x + 1, y + h - FOOTER + 8, w - 2, 1, 0x1AECEAF4);
		ui.button("done", I18n.get("gui.done"), x + w - 28 - 240, y + h - 57, 240, 44, true, this::onClose);
	}

	private void card(Canvas c, Shown shown, float x, float y, float w, float picture) {
		Capture capture = shown.capture;
		float hover = ui.area("capture " + capture.id(), capture.place, x, y, w, picture + LABEL, () -> open(capture));
		c.rounded(x, y, w, picture + LABEL, 14, Palette.mix(0xFF221E2D, 0xFF342D43, hover));
		ScreenshotsScreen.fitted(c, pictures.of(capture.picture()), x + 6, y + 6, w - 12, picture - 6);
		c.text(Face.MEDIUM, 16, c.fit(Face.MEDIUM, 16, capture.place, w - 70), x + 14, y + picture + 22, Palette.TEXT);
		String detail = shown.date + (capture.lods == Capture.Lods.SAVED ? " · " + t("studio.lods") : "");
		c.text(Face.REGULAR, 14, c.fit(Face.REGULAR, 14, detail, w - 70), x + 14, y + picture + 45, Palette.TEXT_SECONDARY);
		ui.iconButton("delete " + capture.id(), Icon.CLOSE, t("screenshots.delete"), x + w - 28, y + picture + LABEL / 2, 36, 20, false,
			() -> askDelete(shown));
		if (hover > 0.02F) {
			c.outline(x, y, w, picture + LABEL, 14, 1.5F, Palette.fade(Palette.ACCENT, hover));
		}
	}

	private void open(Capture capture) {
		if (!Studio.canOpen(capture)) {
			ask(t("studio.newer.title"), t("studio.newer.message", capture.minecraft), I18n.get("gui.ok"), () -> { }, null);
			return;
		}
		// Opening draws frames of its own, so it has to wait until this one is done.
		opening = capture;
	}

	private void askDelete(Shown shown) {
		ask(t("studio.delete.title"), t("studio.delete.message", shown.capture.place, shown.date), t("screenshots.delete"), () -> {
			try {
				pictures.forget(shown.capture.picture());
				shown.capture.delete();
			} catch (IOException e) {
				LumaClient.LOGGER.warn("Could not delete the capture in {}", shown.capture.folder(), e);
			}
			look();
		}, () -> { });
	}

	@Override
	public void tick() {
		Capture wanted = opening;
		if (wanted != null) {
			opening = null;
			// It replaces this screen, which other mods still expect to be there at the end of its tick.
			minecraft.schedule(() -> Studio.open(wanted, this));
		}
	}

	@Override
	protected void scrolled(float amount) {
		scroll.by(amount);
	}

	@Override
	public void onClose() {
		ui.release();
		minecraft.gui.setScreen(parent == null ? new LumaTitleScreen() : parent);
	}

	@Override
	public void removed() {
		super.removed();
		pictures.close();
	}
}
