package cc.lumaapp.client.data;

import net.minecraft.resources.Identifier;

/** A world or server the Play card can open. */
public interface PlayTarget extends AutoCloseable {
	String name();

	Identifier icon();

	/** Short line under the name. */
	String detail();

	/** Green, amber or red dot in front of the detail line, or 0 for none. */
	int dot();

	void play(net.minecraft.client.gui.screens.Screen parent);

	@Override
	void close();
}
