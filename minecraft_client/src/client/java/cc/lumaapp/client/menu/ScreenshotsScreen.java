package cc.lumaapp.client.menu;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.mc.Game;
import cc.lumaapp.client.studio.Capture;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import com.mojang.blaze3d.platform.InputConstants;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Instant;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.time.format.FormatStyle;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;
import java.util.stream.Stream;
import net.fabricmc.loader.api.FabricLoader;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.input.KeyEvent;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.network.chat.Component;
import org.jspecify.annotations.Nullable;

/** The pictures in the screenshots folder: a grid, and one at a time over the whole panel. */
public final class ScreenshotsScreen extends PanelScreen {
	private static final float NARROWEST = 260;
	private static final float GAP = 14;
	private static final float LABEL = 40;
	private static final float FOOTER = 78;
	private static final int LOOK_EVERY = 40;

	private record Shot(Path file, String name, String date, long modified, long bytes) {
	}

	private final Path folder = FabricLoader.getInstance().getGameDir().resolve("screenshots");
	private final ScreenshotPictures small = new ScreenshotPictures(480);
	private final ScreenshotPictures large = new ScreenshotPictures(2560);
	private final Scroller scroll = new Scroller("screenshots");
	private List<Shot> shots = List.of();
	private List<Shot> shown = List.of();
	private @Nullable Shot viewing;
	private int ticks;

	public ScreenshotsScreen(@Nullable Screen parent) {
		super(Component.translatable("luma_client.screenshots"), parent, SettingRow.own("screenshots.search"));
		look();
	}

	private static String t(String key, Object... values) {
		return I18n.get("luma_client." + key, values);
	}

	/** Reads the folder again, the newest picture first. */
	private void look() {
		List<Shot> found = new ArrayList<>();
		Locale locale = Locale.forLanguageTag(minecraft.getLanguageManager().getSelected().replace('_', '-'));
		DateTimeFormatter format = DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)
			.withLocale(locale).withZone(ZoneId.systemDefault());
		if (Files.isDirectory(folder)) {
			try (Stream<Path> files = Files.list(folder)) {
				files.forEach(file -> {
					String name = String.valueOf(file.getFileName());
					java.io.File on = file.toFile();
					if (name.toLowerCase(Locale.ROOT).endsWith(".png") && on.isFile()) {
						long modified = on.lastModified();
						// The client's font has no narrow space, which Java puts before AM and PM.
						String date = format.format(Instant.ofEpochMilli(modified)).replace('\u202f', ' ');
						found.add(new Shot(file, name, date, modified, on.length()));
					}
				});
			} catch (IOException | UncheckedIOException e) {
				LumaClient.LOGGER.debug("Could not look in {}", folder, e);
			}
		}
		found.sort(Comparator.comparingLong(Shot::modified).thenComparing(Shot::name).reversed());
		for (Shot old : shots) {
			if (!found.contains(old)) {
				small.forget(old.file);
				large.forget(old.file);
			}
		}
		shots = found;
		filter();
		if (viewing != null && !shots.contains(viewing)) {
			close();
		}
	}

	private void filter() {
		String query = search.query();
		shown = query.isEmpty() ? shots : shots.stream()
			.filter(shot -> shot.name.toLowerCase(Locale.ROOT).contains(query) || shot.date.toLowerCase(Locale.ROOT).contains(query))
			.toList();
	}

	@Override
	protected void content(Canvas c, float x, float y, float w, float h) {
		small.nextFrame();
		large.nextFrame();
		filter();
		if (viewing != null) {
			viewer(c, viewing, x, y, w, h);
		} else {
			grid(c, x, y, w, h);
		}
	}

	private void grid(Canvas c, float x, float y, float w, float h) {
		c.text(Face.BOLD, 25, title.getString() + "  " + shown.size(), x + 28, y + 36, Palette.TEXT);
		String key = minecraft.options.keyScreenshot.getTranslatedKeyMessage().getString();
		c.text(Face.REGULAR, 15, c.fit(Face.REGULAR, 15, t("screenshots.hint", key), w - 420), x + 28, y + 64, Palette.TEXT_SECONDARY);
		search.draw(ui, x + w - 28 - 320, y + 26, 320, 44);

		float top = y + 96;
		float room = h - 96 - FOOTER;
		float wide = w - 56;
		int columns = Math.max(1, (int) ((wide + GAP) / (NARROWEST + GAP)));
		float card = (wide - GAP * (columns - 1)) / columns;
		float picture = card * 9 / 16;
		float step = picture + LABEL + GAP;
		int rows = (shown.size() + columns - 1) / columns;
		float at = scroll.draw(ui, x + w - 18, top, room, rows * step);
		ui.clip(x + 24, top, wide + 8, room, () -> {
			for (int i = 0; i < shown.size(); i++) {
				float cardY = top + 4 + i / columns * step - at;
				if (cardY + step > top && cardY < top + room) {
					card(c, shown.get(i), x + 28 + i % columns * (card + GAP), cardY, card, picture);
				}
			}
		});
		if (shown.isEmpty()) {
			c.icon(Icon.PHOTOS, x + w / 2, top + room / 2 - 30, 46, Palette.TEXT_MUTED);
			c.centered(Face.REGULAR, 16, t(search.isEmpty() ? "screenshots.none" : "options.nothing"),
				x + w / 2, top + room / 2 + 18, Palette.TEXT_SECONDARY);
		}

		c.fill(x + 1, y + h - FOOTER + 8, w - 2, 1, 0x1AECEAF4);
		float buttonY = y + h - 57;
		ui.button("screenshots folder", t("screenshots.folder"), x + 28, buttonY, 240, 44, false, this::openFolder);
		ui.button("done", I18n.get("gui.done"), x + w - 28 - 240, buttonY, 240, 44, true, this::onClose);
	}

	private void card(Canvas c, Shot shot, float x, float y, float w, float picture) {
		float hover = ui.area("shot " + shot.name, shot.date, x, y, w, picture + LABEL, () -> view(shot));
		c.rounded(x, y, w, picture + LABEL, 14, Palette.mix(0xFF221E2D, 0xFF342D43, hover));
		fitted(c, small.of(shot.file), x + 6, y + 6, w - 12, picture - 6);
		c.text(Face.MEDIUM, 15, c.fit(Face.MEDIUM, 15, shot.date, w - 24), x + 12, y + picture + LABEL / 2,
			Palette.mix(Palette.TEXT_SECONDARY, Palette.TEXT, hover));
		if (hover > 0.02F) {
			c.outline(x, y, w, picture + LABEL, 14, 1.5F, Palette.fade(Palette.ACCENT, hover));
		}
	}

	/** Draws a picture as large as it goes inside an area without stretching it. */
	static void fitted(Canvas c, ScreenshotPictures.@Nullable Picture picture, float x, float y, float w, float h) {
		if (picture == null || picture.id() == null) {
			c.rounded(x, y, w, h, 10, 0x40100D18);
			c.icon(picture == null ? Icon.PHOTOS : Icon.WARNING, x + w / 2, y + h / 2, 30, Palette.TEXT_MUTED);
			return;
		}
		float scale = Math.min(w / picture.width(), h / picture.height());
		float width = picture.width() * scale;
		float height = picture.height() * scale;
		c.image(picture.id(), x + (w - width) / 2, y + (h - height) / 2, width, height, 0, 0, 1, 1, true);
	}

	private void viewer(Canvas c, Shot shot, float x, float y, float w, float h) {
		int at = shown.indexOf(shot);
		c.text(Face.BOLD, 21, shot.date, x + 28, y + 32, Palette.TEXT);
		ScreenshotPictures.Picture full = large.of(shot.file);
		String detail = shot.name + " · " + size(shot.bytes);
		if (full != null && full.id() != null) {
			detail += " · " + full.width() + " × " + full.height();
		}
		c.text(Face.REGULAR, 15, c.fit(Face.REGULAR, 15, detail, w - 180), x + 28, y + 58, Palette.TEXT_SECONDARY);
		if (at >= 0) {
			c.right(Face.MEDIUM, 15, (at + 1) + " / " + shown.size(), x + w - 84, y + 44, Palette.TEXT_MUTED);
		}
		ui.iconButton("close picture", Icon.CLOSE, t("screenshots.back"), x + w - 46, y + 44, this::close);

		ScreenshotPictures.Picture preview = full != null ? full : small.of(shot.file);
		fitted(c, preview, x + 76, y + 80, w - 152, h - 80 - FOOTER);
		float middle = y + 80 + (h - 80 - FOOTER) / 2;
		if (at > 0) {
			ui.iconButton("previous picture", Icon.CHEVRON_LEFT, t("screenshots.previous"), x + 40, middle, 44, 30, true, () -> turn(-1));
		}
		if (at >= 0 && at < shown.size() - 1) {
			ui.iconButton("next picture", Icon.CHEVRON, t("screenshots.next"), x + w - 40, middle, 44, 30, true, () -> turn(1));
		}

		float buttonY = y + h - 57;
		ui.button("delete picture", t("screenshots.delete"), x + 28, buttonY, 200, 44, false, () -> askDelete(shot));
		ui.button("screenshots folder", t("screenshots.folder"), x + w - 28 - 452, buttonY, 240, 44, false, this::openFolder);
		ui.button("open picture", t("screenshots.open"), x + w - 28 - 200, buttonY, 200, 44, true, () -> Game.openFolder(shot.file));
	}

	private static String size(long bytes) {
		return bytes < 1_000_000 ? Math.max(1, bytes / 1000) + " kB" : String.format(Locale.ROOT, "%.1f MB", bytes / 1_000_000.0);
	}

	private void view(Shot shot) {
		viewing = shot;
		setFocused(null);
	}

	private void close() {
		viewing = null;
		large.close();
		setFocused(search.box);
	}

	private void turn(int by) {
		int at = shown.indexOf(viewing);
		if (at >= 0 && at + by >= 0 && at + by < shown.size()) {
			large.close();
			viewing = shown.get(at + by);
		}
	}

	private void openFolder() {
		if (Files.isDirectory(folder) || folder.toFile().mkdirs()) {
			Game.openFolder(folder);
		}
	}

	private void askDelete(Shot shot) {
		ask(t("screenshots.delete.title"), t("screenshots.delete.message", shot.name), t("screenshots.delete"),
			() -> delete(shot), () -> { });
	}

	private void delete(Shot shot) {
		int at = shown.indexOf(shot);
		try {
			Files.deleteIfExists(shot.file);
			Files.deleteIfExists(Capture.previews().resolve(shot.name));
		} catch (IOException e) {
			LumaClient.LOGGER.warn("Could not delete {}", shot.file, e);
			return;
		}
		look();
		if (!shown.isEmpty() && at >= 0) {
			view(shown.get(Math.min(at, shown.size() - 1)));
		}
	}

	@Override
	public boolean keyPressed(KeyEvent event) {
		if (viewing != null && !asking()) {
			switch (event.key()) {
				case InputConstants.KEY_ESCAPE -> close();
				case InputConstants.KEY_LEFT -> turn(-1);
				case InputConstants.KEY_RIGHT -> turn(1);
				default -> ui.key(event);
			}
			return true;
		}
		return super.keyPressed(event);
	}

	@Override
	protected void scrolled(float amount) {
		if (viewing == null) {
			scroll.by(amount);
		} else {
			turn(amount > 0 ? 1 : -1);
		}
	}

	@Override
	public void tick() {
		if (++ticks % LOOK_EVERY == 0 && !asking()) {
			look();
		}
	}

	@Override
	public void removed() {
		super.removed();
		small.close();
		large.close();
	}

	/** The names of the pictures in the list, the newest first; for the client's own checks. */
	public List<String> names() {
		return shown.stream().map(Shot::name).toList();
	}
}
