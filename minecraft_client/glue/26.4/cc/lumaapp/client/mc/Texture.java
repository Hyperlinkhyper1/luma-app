package cc.lumaapp.client.mc;

import com.mojang.blaze3d.platform.NativeImage;
import com.mojang.blaze3d.systems.RenderSystem;
import com.mojang.renderpearl.api.textures.FilterMode;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.render.TextureSetup;
import net.minecraft.client.renderer.texture.ExternalTextureProvider;
import net.minecraft.client.renderer.texture.TextureResources;
import net.minecraft.resources.Identifier;
import org.jspecify.annotations.Nullable;

/** A picture the client uploads itself. Takes the image over and closes it. */
public final class Texture implements AutoCloseable {
	private final TextureResources resources;
	private @Nullable Identifier shownAs;

	public Texture(String label, NativeImage image, FilterMode filter) {
		try (image) {
			resources = TextureResources.from2dImage(
				() -> "luma " + label, image, RenderSystem.getSamplerCache().getClampToEdge(filter));
		}
	}

	/** Lets the game find it by name, until it is closed. */
	public void showAs(Identifier id) {
		shownAs = id;
		Minecraft.getInstance().getTextureManager().registerProvider(id, new ExternalTextureProvider(resources));
	}

	public TextureSetup setup() {
		return TextureSetup.singleTexture(resources.textureView(), resources.sampler());
	}

	public static TextureSetup setup(Identifier id, FilterMode filter) {
		return TextureSetup.singleTexture(
			Minecraft.getInstance().getTextureManager().getTexture(id).textureView(),
			RenderSystem.getSamplerCache().getClampToEdge(filter));
	}

	public int height() {
		return resources.texture().getHeight(0);
	}

	@Override
	public void close() {
		if (shownAs != null) {
			Minecraft.getInstance().getTextureManager().release(shownAs);
			shownAs = null;
		}
		resources.close();
	}
}
