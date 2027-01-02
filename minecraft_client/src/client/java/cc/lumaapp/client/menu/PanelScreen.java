package cc.lumaapp.client.menu;

import cc.lumaapp.client.mc.Game;
import cc.lumaapp.client.mc.OwnScreen;
import cc.lumaapp.client.ui.Canvas;
import com.mojang.blaze3d.platform.InputConstants;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.input.KeyEvent;
import net.minecraft.client.input.MouseButtonEvent;
import net.minecraft.network.chat.Component;
import org.jspecify.annotations.Nullable;

/** One large panel over the village or the world, with a search field and room for a question. */
abstract class PanelScreen extends OwnScreen {
	protected final @Nullable Screen parent;
	protected final Ui ui = new Ui();
	protected final SearchField search;
	private @Nullable Question question;

	protected PanelScreen(Component title, @Nullable Screen parent, Component searchHint) {
		super(title);
		this.parent = parent;
		this.search = new SearchField(searchHint);
	}

	/** Whether a question is waiting for an answer. */
	protected boolean asking() {
		return question != null;
	}

	/** Draws what is in the panel, from its left and top edge. */
	protected abstract void content(Canvas c, float x, float y, float w, float h);

	/** The mouse wheel turned; {@code amount} is how far the list should go down. */
	protected abstract void scrolled(float amount);

	@Override
	protected void init() {
		setFocused(search.box);
	}

	@Override
	public boolean isPauseScreen() {
		return parent != null && parent.isPauseScreen();
	}

	@Override
	protected void draw(GuiGraphicsExtractor graphics) {
		Canvas c = new Canvas(graphics);
		ui.begin(c);
		if (minecraft.level == null) {
			Backdrop.draw(c, width, height, 0, 0, 0);
			graphics.nextStratum();
			Backdrop.blur(graphics);
		}
		c.fill(0, 0, c.width + 1, c.height + 1, 0x66100D18);
		float w = Math.min(1260, c.width - 60);
		float h = Math.min(880, c.height - 60);
		float x = (c.width - w) / 2;
		float y = (c.height - h) / 2;
		c.rounded(x, y, w, h, 22, 0xF217141F);
		c.outline(x, y, w, h, 22, 1, 0x26ECEAF4);
		content(c, x, y, w, h);
		if (question != null) {
			question.draw(c, ui, this::answer);
		}
		ui.end();
	}

	/** Shows a question over the panel. Without {@code onNo} it only has the one button. */
	protected void ask(String title, String message, String yes, Runnable onYes, @Nullable Runnable onNo) {
		question = new Question(title, message, yes, onYes, onNo);
	}

	private void answer(Runnable action) {
		question = null;
		action.run();
	}

	@Override
	public boolean mouseClicked(MouseButtonEvent event, boolean doubleClick) {
		if (Game.isLeft(event.button()) && ui.c != null) {
			ui.click(ui.c.toDesign(event.x()), ui.c.toDesign(event.y()));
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
	public boolean mouseScrolled(double x, double y, double scrollX, double scrollY) {
		if (question == null) {
			scrolled((float) -scrollY * 90);
		}
		return true;
	}

	@Override
	public boolean keyPressed(KeyEvent event) {
		if (question != null) {
			if (event.key() == InputConstants.KEY_ESCAPE) {
				answer(question.otherwise());
			} else {
				ui.key(event);
			}
			return true;
		}
		if (event.key() == InputConstants.KEY_ESCAPE && !search.isEmpty()) {
			search.clear();
			return true;
		}
		if (ui.key(event)) {
			return true;
		}
		float step = switch (event.key()) {
			case InputConstants.KEY_UP -> -60;
			case InputConstants.KEY_DOWN -> 60;
			case InputConstants.KEY_PAGEUP -> -420;
			case InputConstants.KEY_PAGEDOWN -> 420;
			default -> 0;
		};
		if (step != 0) {
			scrolled(step);
			return true;
		}
		return super.keyPressed(event);
	}

	@Override
	public void onClose() {
		ui.release();
		minecraft.gui.setScreen(parent);
	}

	@Override
	public void removed() {
		setFocused(null);
		minecraft.options.save();
	}

	/** Where a button is, in window pixels; for the client's own checks. */
	public float[] middleOf(String id) {
		return ui.middleOf(id);
	}
}
