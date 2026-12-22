package cc.lumaapp.client.mc;

import com.mojang.blaze3d.platform.NativeImage;
import com.mojang.blaze3d.systems.RenderSystem;
import com.mojang.renderpearl.api.GpuFormat;
import com.mojang.renderpearl.api.textures.FilterMode;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.render.TextureSetup;
import net.minecraft.client.renderer.texture.AbstractTexture;
import net.minecraft.resources.Identifier;
import org.jspecify.annotations.Nullable;

/** A picture the client uploads itself. Takes the image over and closes it. */
public final class Texture extends AbstractTexture {
	private static final int COPY_TO_AND_SAMPLE = 5;
	private @Nullable Identifier shownAs;

	public Texture(String label, NativeImage image, FilterMode filter) {
		try (image) {
			var device = RenderSystem.getDevice();
			texture = device.createTexture(
				() -> "luma " + label, COPY_TO_AND_SAMPLE, GpuFormat.RGBA8_UNORM, image.getWidth(), image.getHeight(), 1, 1);
			textureView = device.createTextureView(texture);
			sampler = RenderSystem.getSamplerCache().getClampToEdge(filter);
			device.createCommandEncoder().writeToTexture(texture, image);
		}
	}

	/** Lets the game find it by name, until it is closed. */
	public void showAs(Identifier id) {
		shownAs = id;
		Minecraft.getInstance().getTextureManager().register(id, this);
	}

	public TextureSetup setup() {
		return TextureSetup.singleTexture(getTextureView(), getSampler());
	}

	public static TextureSetup setup(Identifier id, FilterMode filter) {
		return TextureSetup.singleTexture(
			Minecraft.getInstance().getTextureManager().getTexture(id).getTextureView(),
			RenderSystem.getSamplerCache().getClampToEdge(filter));
	}

	public int height() {
		return getTexture().getHeight(0);
	}

	@Override
	public void close() {
		if (shownAs != null) {
			Identifier id = shownAs;
			shownAs = null;
			// Closes this again, which then finds nothing left to do.
			Minecraft.getInstance().getTextureManager().release(id);
		}
		super.close();
	}
}
