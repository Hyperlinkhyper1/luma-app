package cc.lumaapp.client.mc;

import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.screens.TitleScreen;

/** A title screen that draws all of itself. */
public abstract class OwnTitleScreen extends TitleScreen {
	protected OwnTitleScreen(boolean fading) {
		super(fading);
	}

	protected abstract void draw(GuiGraphicsExtractor graphics);

	@Override
	public void extractRenderState(GuiGraphicsExtractor graphics, int mouseX, int mouseY, float partialTicks) {
		draw(graphics);
	}
}
