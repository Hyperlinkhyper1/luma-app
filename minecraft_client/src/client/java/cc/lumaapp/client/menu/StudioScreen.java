package cc.lumaapp.client.menu;

import cc.lumaapp.client.mc.Game;
import cc.lumaapp.client.mc.OwnScreen;
import cc.lumaapp.client.studio.Capture;
import cc.lumaapp.client.studio.RenderSize;
import cc.lumaapp.client.studio.ShaderChoice;
import cc.lumaapp.client.studio.Studio;
import cc.lumaapp.client.studio.StudioRender;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import com.mojang.blaze3d.platform.InputConstants;
import java.util.ArrayList;
import java.util.List;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.input.KeyEvent;
import net.minecraft.client.input.MouseButtonEvent;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.network.chat.Component;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/** The panel of the studio: the shader pack, the field of view and the size of the picture. Beside it the player flies on. */
public final class StudioScreen extends OwnScreen {
	private static final float WIDTH = 400;
	private static final float EDGE = 28;
	private static final float INSET = 24;
	private static final float SHAPE = 16 / 9F;
	private static final int NARROWEST_VIEW = 10;
	private static final int WIDEST_VIEW = 110;
	/** A shader pack takes seconds to compile, so going past one doesn't load it. */
	private static final long SETTLES = 700;

	private static RenderSize size = RenderSize.ULTRA_HD;

	private final Ui ui = new Ui();
	private final List<String> packs = new ArrayList<>();
	private int pack;
	private long applyAt;
	private boolean announced;
	private @Nullable String broken;
	private float panelX;
	private float panelY;
	private float panelHeight;

	public StudioScreen() {
		super(Component.translatable("luma_client.studio"));
	}

	private static String t(String key, Object... values) {
		return I18n.get("luma_client." + key, values);
	}

	@Override
	public void added() {
		super.added();
		packs.clear();
		packs.add("");
		if (ShaderChoice.available()) {
			packs.addAll(ShaderChoice.all());
			pack = Math.max(0, packs.indexOf(ShaderChoice.current()));
		}
	}

	@Override
	public boolean isPauseScreen() {
		return false;
	}

	@Override
	protected void draw(GuiGraphicsExtractor graphics) {
		StudioRender render = StudioRender.current();
		if (StudioRender.running() && render != null) {
			drawing(graphics, render);
			return;
		}
		Canvas c = new Canvas(graphics);
		ui.begin(c);
		guides(c);
		panel(c, render);
		ui.end();
		if (applyAt != 0 && announced && Util.getMillis() >= applyAt) {
			// The frame before this one told the player to wait.
			apply();
		}
		announced = applyAt != 0 && Util.getMillis() >= applyAt - SETTLES / 2;
	}

	/** Darkens what is beside the picture in a window that is wider. */
	private static void guides(Canvas c) {
		float picture = c.height * SHAPE;
		float beside = (c.width - picture) / 2;
		if (beside > 2) {
			c.fill(0, 0, beside, c.height + 1, 0x80100D18);
			c.fill(c.width - beside, 0, beside + 1, c.height + 1, 0x80100D18);
		}
	}

	private void panel(Canvas c, @Nullable StudioRender render) {
		Capture capture = Studio.capture();
		boolean shaders = ShaderChoice.available();
		float h = 560;
		float x = c.width - WIDTH - EDGE;
		float y = (c.height - h) / 2;
		panelX = x;
		panelY = y;
		panelHeight = h;
		float left = x + INSET;
		float w = WIDTH - INSET * 2;
		c.rounded(x, y, WIDTH, h, 20, 0xF217141F);
		c.outline(x, y, WIDTH, h, 20, 1, 0x26ECEAF4);
		c.text(Face.BOLD, 23, title.getString(), left, y + 36, Palette.TEXT);
		if (capture != null) {
			String detail = capture.place + (capture.lods == Capture.Lods.SAVED ? " · " + t("studio.lods") : "");
			c.text(Face.REGULAR, 15, c.fit(Face.REGULAR, 15, detail, w), left, y + 62, Palette.TEXT_SECONDARY);
		}

		float at = y + 104;
		c.text(Face.MEDIUM, 15, t("studio.shader"), left, at, Palette.TEXT_SECONDARY);
		if (shaders) {
			ui.choice("shader", t("studio.shader"), packs.get(pack).isEmpty() ? t("studio.shader.none") : packs.get(pack).replaceAll("(?i)\\.zip$", ""),
				left, at + 34, w, this::step);
			boolean loading = applyAt != 0;
			String below = loading ? t("studio.shader.loading") : broken != null ? t("studio.shader.broken") : null;
			if (below != null) {
				c.text(Face.REGULAR, 14, c.fit(Face.REGULAR, 14, below, w), left, at + 70, loading ? Palette.TEXT_MUTED : Palette.ACCENT);
			} else if (pack != 0) {
				float hover = ui.area("shader settings", t("studio.shader.settings"), left, at + 58, w, 26, this::shaderSettings);
				c.text(Face.MEDIUM, 14, t("studio.shader.settings"), left, at + 70, Palette.mix(Palette.TEXT_SECONDARY, Palette.TEXT, hover));
			}
		} else {
			List<String> lines = c.wrap(Face.REGULAR, 14, t("studio.shader.iris"), w, 2);
			for (int i = 0; i < lines.size(); i++) {
				c.text(Face.REGULAR, 14, lines.get(i), left, at + 28 + i * 20, Palette.TEXT_MUTED);
			}
		}

		at = y + 208;
		c.text(Face.MEDIUM, 15, I18n.get("options.fov"), left, at, Palette.TEXT_SECONDARY);
		c.right(Face.MEDIUM, 15, Math.round(Studio.fov()) + "°", left + w, at, Palette.TEXT);
		ui.slider("fov", I18n.get("options.fov"), left + 9, at + 28, w - 18, (Studio.fov() - NARROWEST_VIEW) / (WIDEST_VIEW - NARROWEST_VIEW),
			value -> Studio.setFov(Math.round(NARROWEST_VIEW + value * (WIDEST_VIEW - NARROWEST_VIEW))), () -> { },
			by -> Studio.setFov(Math.clamp(Studio.fov() + by, NARROWEST_VIEW, WIDEST_VIEW)));

		at = y + 280;
		c.text(Face.MEDIUM, 15, t("studio.size"), left, at, Palette.TEXT_SECONDARY);
		RenderSize[] sizes = RenderSize.values();
		ui.choice("size", t("studio.size"), size.label, left, at + 34, w,
			by -> size = sizes[Math.floorMod(size.ordinal() + by, sizes.length)]);
		c.text(Face.REGULAR, 14, size.width + " × " + size.height, left, at + 70, Palette.TEXT_MUTED);

		result(c, render, left, y + 388, w);

		float buttons = y + h - 126;
		boolean busy = applyAt != 0 || render != null && render.stage() == StudioRender.Stage.SAVING;
		if (busy) {
			ui.shut(() -> ui.button("render", t("studio.render"), left, buttons, w, 48, false, () -> { }));
		} else {
			ui.button("render", t("studio.render"), left, buttons, w, 48, true, this::render);
		}
		float half = (w - 12) / 2;
		ui.button("leave", t("studio.leave"), left, buttons + 58, half, 44, false, () -> minecraft.schedule(Studio::leave));
		ui.button("fly", t("studio.fly"), left + half + 12, buttons + 58, half, 44, false, this::onClose);
	}

	private static void result(Canvas c, @Nullable StudioRender render, float x, float y, float w) {
		if (render == null) {
			return;
		}
		switch (render.stage()) {
			case SAVING -> {
				c.text(Face.REGULAR, 14, t("studio.saving"), x, y, Palette.TEXT_SECONDARY);
				bar(c, x, y + 18, w, render.progress());
			}
			case DONE -> c.text(Face.REGULAR, 14, c.fit(Face.REGULAR, 14, t("studio.saved", String.valueOf(render.file().getFileName())), w), x, y, Palette.SUCCESS);
			case FAILED -> c.text(Face.REGULAR, 14, c.fit(Face.REGULAR, 14, t("studio.failed"), w), x, y, Palette.ACCENT);
			default -> { }
		}
	}

	private static void bar(Canvas c, float x, float y, float w, double part) {
		c.rounded(x, y, w, 6, 3, 0x33FFFFFF);
		c.rounded(x, y, Math.max(6, w * (float) Math.clamp(part, 0, 1)), 6, 3, Palette.ACCENT);
	}

	/** While it draws, the window only shows the bottom left corner of a much larger frame. */
	private static void drawing(GuiGraphicsExtractor graphics, StudioRender render) {
		Canvas c = new Canvas(graphics, render.zoom());
		int[] visible = render.visible();
		float w = visible[0] / c.unit;
		float h = visible[1] / c.unit;
		float top = c.height - h;
		c.fill(0, 0, c.width + 1, c.height + 1, 0xFF100D18);
		float wide = Math.min(460, w - 60);
		float x = (w - wide) / 2;
		float y = top + h / 2;
		c.centered(Face.BOLD, 24, t("studio.drawing", render.size().label), w / 2, y - 44, Palette.TEXT);
		c.centered(Face.REGULAR, 15, t(render.stage() == StudioRender.Stage.LOADING ? "studio.loading" : "studio.drawing.detail"), w / 2, y - 14, Palette.TEXT_SECONDARY);
		bar(c, x, y + 12, wide, render.progress());
		c.centered(Face.REGULAR, 14, t("studio.cancel"), w / 2, y + 44, Palette.TEXT_MUTED);
	}

	private void step(int by) {
		pack = Math.floorMod(pack + by, packs.size());
		broken = null;
		applyAt = Util.getMillis() + SETTLES;
	}

	private void apply() {
		applyAt = 0;
		String wanted = packs.get(pack);
		minecraft.execute(() -> broken = ShaderChoice.use(wanted) ? null : wanted);
	}

	private void shaderSettings() {
		Screen settings = Neighbours.shaders(this);
		if (settings != null) {
			minecraft.gui.setScreen(settings);
		}
	}

	private void render() {
		if (!StudioRender.start(size)) {
			broken = null;
		}
	}

	/** Chooses the size; for the client's own checks. */
	public static void choose(RenderSize wanted) {
		size = wanted;
	}

	@Override
	public boolean mouseClicked(MouseButtonEvent event, boolean doubleClick) {
		if (!Game.isLeft(event.button()) || ui.c == null || StudioRender.running()) {
			return true;
		}
		float x = ui.c.toDesign(event.x());
		float y = ui.c.toDesign(event.y());
		if (!ui.click(x, y) && (x < panelX || y < panelY || x > panelX + WIDTH || y > panelY + panelHeight)) {
			onClose();
		}
		return true;
	}

	@Override
	public boolean mouseReleased(MouseButtonEvent event) {
		if (Game.isLeft(event.button())) {
			ui.release();
		}
		return true;
	}

	@Override
	public boolean keyPressed(KeyEvent event) {
		if (StudioRender.running()) {
			if (event.key() == InputConstants.KEY_ESCAPE) {
				StudioRender.cancel();
			}
			return true;
		}
		return ui.key(event) || super.keyPressed(event);
	}

	@Override
	public void onClose() {
		ui.release();
		if (applyAt != 0) {
			apply();
		}
		minecraft.gui.setScreen(null);
	}

	/** Where a button is, in window pixels; for the client's own checks. */
	public float[] middleOf(String id) {
		return ui.middleOf(id);
	}
}
