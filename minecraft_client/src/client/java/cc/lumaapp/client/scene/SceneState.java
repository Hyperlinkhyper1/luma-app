package cc.lumaapp.client.scene;

import net.minecraft.client.gui.navigation.ScreenRectangle;
import net.minecraft.client.renderer.entity.state.AvatarRenderState;
import net.minecraft.client.renderer.state.gui.pip.PictureInPictureRenderState;
import org.joml.Matrix4f;
import org.jspecify.annotations.Nullable;

/** One frame of the menu's 3D backdrop, filling the window. */
public record SceneState(int x1, int y1, Matrix4f view, float fov, AvatarRenderState player) implements PictureInPictureRenderState {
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
