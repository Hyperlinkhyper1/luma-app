package cc.lumaapp.client.ui;

import cc.lumaapp.client.LumaClient;
import com.mojang.blaze3d.platform.NativeImage;
import com.mojang.renderpearl.api.textures.FilterMode;
import java.io.IOException;
import java.io.InputStream;
import java.nio.ByteBuffer;
import java.nio.IntBuffer;
import java.util.HashMap;
import java.util.Map;
import java.util.stream.IntStream;
import net.minecraft.client.gui.render.TextureSetup;
import net.minecraft.client.renderer.texture.TextureResources;
import org.lwjgl.stb.STBTTFontinfo;
import org.lwjgl.stb.STBTruetype;
import org.lwjgl.system.MemoryStack;
import org.lwjgl.system.MemoryUtil;

/** A bundled font, drawn at whole pixel sizes so text stays sharp at any window size. */
public enum Face {
	REGULAR("roboto-regular.ttf"),
	MEDIUM("roboto-medium.ttf"),
	BOLD("roboto-bold.ttf"),
	ICONS("icons.otf");

	private static final int[] TEXT_CHARACTERS = IntStream.concat(
		IntStream.concat(IntStream.rangeClosed(0x20, 0x7E), IntStream.rangeClosed(0xA0, 0x17F)),
		IntStream.of(0x2013, 0x2014, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2026, 0x20AC)).toArray();

	private final String file;
	private STBTTFontinfo font;
	private ByteBuffer data;

	Face(String file) {
		this.file = file;
	}

	record Glyph(int u, int v, int width, int height, int left, int top, float advance) {
	}

	record Sheet(
		TextureResources texture, TextureSetup setup, Map<Integer, Glyph> glyphs, int size, float ascent, float height
	) implements Textures.Painted {
	}

	private record Key(Face face, int pixels) {
	}

	private STBTTFontinfo font() {
		if (font == null) {
			String path = "/assets/" + LumaClient.ID + "/font/" + file;
			try (InputStream in = Face.class.getResourceAsStream(path)) {
				if (in == null) {
					throw new IOException("Missing " + path);
				}
				byte[] bytes = in.readAllBytes();
				data = MemoryUtil.memAlloc(bytes.length).put(bytes).flip();
			} catch (IOException e) {
				throw new IllegalStateException("Could not read a bundled font", e);
			}
			font = STBTTFontinfo.create();
			if (!STBTruetype.stbtt_InitFont(font, data)) {
				throw new IllegalStateException("Could not read the bundled font " + file);
			}
		}
		return font;
	}

	Sheet sheet(int pixels) {
		return Textures.get(new Key(this, pixels), () -> paint(pixels));
	}

	/** Whether every character has a glyph here; anything else is left to the game's font. */
	static boolean covers(String text) {
		return text.codePoints().allMatch(c -> c >= 0x20 && c <= 0x7E || c >= 0xA0 && c <= 0x17F
			|| c >= 0x2013 && c <= 0x20AC && IntStream.of(TEXT_CHARACTERS).anyMatch(known -> known == c));
	}

	private Sheet paint(int pixels) {
		STBTTFontinfo info = font();
		int[] characters = this == ICONS
			? java.util.Arrays.stream(Icon.values()).mapToInt(icon -> icon.codePoint).toArray()
			: TEXT_CHARACTERS;
		float scale = this == ICONS
			? STBTruetype.stbtt_ScaleForMappingEmToPixels(info, pixels)
			: STBTruetype.stbtt_ScaleForPixelHeight(info, pixels * 1.17F);
		int sheetWidth = Math.max(256, pixels * 20);
		Map<Integer, Glyph> glyphs = new HashMap<>();
		Map<Integer, ByteBuffer> bitmaps = new HashMap<>();
		int penX = 1;
		int penY = 1;
		int rowHeight = 0;
		float ascent;
		float height;
		try (MemoryStack stack = MemoryStack.stackPush()) {
			IntBuffer a = stack.mallocInt(1);
			IntBuffer b = stack.mallocInt(1);
			IntBuffer c = stack.mallocInt(1);
			IntBuffer d = stack.mallocInt(1);
			STBTruetype.stbtt_GetFontVMetrics(info, a, b, c);
			ascent = a.get(0) * scale;
			height = (a.get(0) - b.get(0)) * scale;
			for (int character : characters) {
				STBTruetype.stbtt_GetCodepointHMetrics(info, character, a, b);
				float advance = a.get(0) * scale;
				STBTruetype.stbtt_GetCodepointBitmapBox(info, character, scale, scale, a, b, c, d);
				int w = c.get(0) - a.get(0);
				int h = d.get(0) - b.get(0);
				if (penX + w + 1 > sheetWidth) {
					penX = 1;
					penY += rowHeight + 1;
					rowHeight = 0;
				}
				glyphs.put(character, new Glyph(penX, penY, w, h, a.get(0), b.get(0), advance));
				if (w > 0 && h > 0) {
					ByteBuffer bitmap = MemoryUtil.memCalloc(w * h);
					STBTruetype.stbtt_MakeCodepointBitmap(info, bitmap, w, h, w, scale, scale, character);
					bitmaps.put(character, bitmap);
				}
				penX += w + 1;
				rowHeight = Math.max(rowHeight, h);
			}
		}
		NativeImage image = new NativeImage(sheetWidth, penY + rowHeight + 1, true);
		bitmaps.forEach((character, bitmap) -> {
			Glyph glyph = glyphs.get(character);
			for (int y = 0; y < glyph.height; y++) {
				for (int x = 0; x < glyph.width; x++) {
					int alpha = bitmap.get(y * glyph.width + x) & 0xFF;
					image.setPixel(glyph.u + x, glyph.v + y, alpha << 24 | 0xFFFFFF);
				}
			}
			MemoryUtil.memFree(bitmap);
		});
		TextureResources texture = Textures.upload(name() + " " + pixels, image, FilterMode.NEAREST);
		return new Sheet(
			texture, TextureSetup.singleTexture(texture.textureView(), texture.sampler()), glyphs, sheetWidth, ascent, height);
	}
}
