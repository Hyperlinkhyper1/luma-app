package cc.lumaapp.client.scene;

import java.util.List;
import net.minecraft.client.gui.navigation.ScreenRectangle;
import net.minecraft.client.renderer.state.gui.pip.PictureInPictureRenderState;
import org.joml.Matrix4f;
import org.jspecify.annotations.Nullable;

/**
 * One frame of the menu's 3D backdrop, filling the window. {@code doors} is how
 * far each door of the place is open, 0 to 1.
 */
public record SceneState(
	int x1, int y1, Place place, Matrix4f view, float fov, List<Figure> figures, float[] doors
) implements PictureInPictureRenderState {
	@Override
	public int x0() {
		return 0;
	}

	@Override
	public int y0() {
		return 0;
	}

	@Override
	public float scale() {
		return 1.0F;
	}

	@Override
	public @Nullable ScreenRectangle scissorArea() {
		return null;
	}

	@Override
	public ScreenRectangle bounds() {
		return new ScreenRectangle(0, 0, x1, y1);
	}
}
