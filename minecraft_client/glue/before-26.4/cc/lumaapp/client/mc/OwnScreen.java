package cc.lumaapp.client.mc;

import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.network.chat.Component;

/** A screen that draws all of itself, its background included. */
public abstract class OwnScreen extends Screen {
	protected OwnScreen(Component title) {
		super(title);
	}

	protected abstract void draw(GuiGraphicsExtractor graphics);

	@Override
	public void extractBackground(GuiGraphicsExtractor graphics, int mouseX, int mouseY, float partialTicks) {
	}

	@Override
	public void extractRenderState(GuiGraphicsExtractor graphics, int mouseX, int mouseY, float partialTicks) {
		draw(graphics);
	}
}
