package cc.lumaapp.client.ui;

import cc.lumaapp.client.mc.Quads;
import cc.lumaapp.client.mc.Texture;
import cc.lumaapp.client.widget.Compact;
import com.mojang.renderpearl.api.textures.FilterMode;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Comparator;
import java.util.List;
import net.minecraft.client.Minecraft;
import net.minecraft.client.color.block.BlockTintSource;
import net.minecraft.client.gui.Font;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.navigation.ScreenRectangle;
import net.minecraft.client.gui.render.TextureSetup;
import net.minecraft.client.model.geom.builders.UVPair;
import net.minecraft.client.renderer.block.BlockStateModelSet;
import net.minecraft.client.renderer.block.dispatch.BlockStateModelPart;
import net.minecraft.client.renderer.texture.TextureAtlas;
import net.minecraft.client.renderer.texture.TextureAtlasSprite;
import net.minecraft.client.resources.model.geometry.BakedQuad;
import net.minecraft.core.Direction;
import net.minecraft.resources.Identifier;
import net.minecraft.util.RandomSource;
import net.minecraft.world.level.block.state.BlockState;
import org.joml.Vector3fc;
import org.jspecify.annotations.Nullable;

/**
 * Draws in design units: 1920 by 1080 is a full window, whatever the game's
 * own GUI scale says. Everything lands on whole pixels, so text and borders
 * are as sharp as the screen allows.
 */
public final class Canvas {
	private static final float SMALLEST_UNIT = 0.62F;
	/** How large a pixel of the overlay is, in design units, before it is rounded to whole pixels of the screen. */
	private static final float OVERLAY_PIXEL = 1.7F;

	public final GuiGraphicsExtractor graphics;
	/** Real pixels per design unit. */
	public final float unit;
	public final float width;
	public final float height;
	private final int guiScale;
	private float alpha = 1.0F;

	private float[] vertices = new float[64];
	private int[] colors = new int[16];
	private int count;

	public Canvas(GuiGraphicsExtractor graphics) {
		this(graphics, 1.0F);
	}

	public Canvas(GuiGraphicsExtractor graphics, float zoom) {
		Textures.beginFrame();
		var window = Minecraft.getInstance().getWindow();
		this.graphics = graphics;
		this.guiScale = window.getGuiScale();
		this.unit = Math.max(SMALLEST_UNIT, Math.min(window.getWidth() / 1920.0F, window.getHeight() / 1080.0F)) * zoom;
		this.width = window.getWidth() / unit;
		this.height = window.getHeight() / unit;
	}

	private Canvas(GuiGraphicsExtractor graphics, int guiScale, int pixel) {
		var window = Minecraft.getInstance().getWindow();
		this.graphics = graphics;
		this.guiScale = guiScale;
		this.unit = pixel;
		this.width = (float) window.getWidth() / pixel;
		this.height = (float) window.getHeight() / pixel;
	}

	/** A canvas whose unit is one pixel of pixel art, always a whole number of pixels on the screen. */
	public static Canvas pixels(GuiGraphicsExtractor graphics, float zoom) {
		Textures.beginFrame();
		var window = Minecraft.getInstance().getWindow();
		float scale = Math.min(window.getWidth() / 1920.0F, window.getHeight() / 1080.0F);
		return new Canvas(graphics, window.getGuiScale(), Math.max(1, Math.round(OVERLAY_PIXEL * scale * zoom)));
	}

	private Canvas(GuiGraphicsExtractor graphics, int guiScale) {
		this.graphics = graphics;
		this.guiScale = guiScale;
		this.unit = guiScale;
		this.width = graphics.guiWidth();
		this.height = graphics.guiHeight();
	}

	/**
	 * A canvas that measures in the game's own GUI units, for drawing among its
	 * widgets. It is not a new frame, so any number may be made in one.
	 */
	public static Canvas inGui(GuiGraphicsExtractor graphics) {
		return new Canvas(graphics, Minecraft.getInstance().getWindow().getGuiScale());
	}

	public float mouseX() {
		var minecraft = Minecraft.getInstance();
		return toDesign(minecraft.mouseHandler.getScaledXPos(minecraft.getWindow()) + Compact.left());
	}

	public float mouseY() {
		var minecraft = Minecraft.getInstance();
		return toDesign(minecraft.mouseHandler.getScaledYPos(minecraft.getWindow()) + Compact.top());
	}

	public float toDesign(double gui) {
		return (float) (gui * guiScale / unit);
	}

	public float toPixels(float design) {
		return design * unit;
	}

	public void alpha(float value) {
		alpha = value;
	}

	private int px(float design) {
		return Math.round(design * unit);
	}

	private void quad(float x0, float y0, float x1, float y1, float u0, float v0, float u1, float v1, int top, int bottom) {
		reserve();
		vertex(x0, y0, u0, v0, top);
		vertex(x0, y1, u0, v1, bottom);
		vertex(x1, y1, u1, v1, bottom);
		vertex(x1, y0, u1, v0, top);
	}

	/** Makes room for one more quad. */
	private void reserve() {
		if ((count + 4) * 4 > vertices.length) {
			vertices = Arrays.copyOf(vertices, vertices.length * 2);
			colors = Arrays.copyOf(colors, colors.length * 2);
		}
	}

	private void vertex(float x, float y, float u, float v, int color) {
		int at = count * 4;
		vertices[at] = x / guiScale;
		vertices[at + 1] = y / guiScale;
		vertices[at + 2] = u;
		vertices[at + 3] = v;
		colors[count++] = alpha >= 1.0F ? color : Palette.fade(color, alpha);
	}

	private void flush(TextureSetup setup) {
		if (count == 0) {
			return;
		}
		float minX = Float.MAX_VALUE;
		float minY = Float.MAX_VALUE;
		float maxX = -Float.MAX_VALUE;
		float maxY = -Float.MAX_VALUE;
		for (int i = 0; i < count; i++) {
			minX = Math.min(minX, vertices[i * 4]);
			maxX = Math.max(maxX, vertices[i * 4]);
			minY = Math.min(minY, vertices[i * 4 + 1]);
			maxY = Math.max(maxY, vertices[i * 4 + 1]);
		}
		int left = (int) Math.floor(minX);
		int top = (int) Math.floor(minY);
		ScreenRectangle bounds = new ScreenRectangle(
			left, top, Math.max(1, (int) Math.ceil(maxX) - left), Math.max(1, (int) Math.ceil(maxY) - top));
		ScreenRectangle scissor = graphics.scissorStack.peek();
		if (scissor != null) {
			bounds = scissor.intersection(bounds);
		}
		if (bounds != null) {
			graphics.guiRenderState.addGuiElement(new Quads(
				setup, Arrays.copyOf(vertices, count * 4), Arrays.copyOf(colors, count), scissor, bounds));
		}
		count = 0;
	}

	public void fill(float x, float y, float w, float h, int color) {
		gradient(x, y, w, h, color, color);
	}

	public void gradient(float x, float y, float w, float h, int top, int bottom) {
		quad(px(x), px(y), px(x + w), px(y + h), 0, 0, 0, 0, top, bottom);
		flush(TextureSetup.noTexture());
	}

	public void rounded(float x, float y, float w, float h, float radius, int color) {
		nineSlice(x, y, w, h, radius, 0, color, color);
	}

	public void rounded(float x, float y, float w, float h, float radius, int top, int bottom) {
		nineSlice(x, y, w, h, radius, 0, top, bottom);
	}

	public void outline(float x, float y, float w, float h, float radius, float stroke, int color) {
		nineSlice(x, y, w, h, radius, Math.max(1, px(stroke)), color, color);
	}

	public void panel(float x, float y, float w, float h, float radius) {
		rounded(x, y, w, h, radius, Palette.PANEL);
		outline(x, y, w, h, radius, 1, 0x26ECEAF4);
	}

	private void nineSlice(float x, float y, float w, float h, float radius, int stroke, int top, int bottom) {
		int x0 = px(x);
		int y0 = px(y);
		int x1 = px(x + w);
		int y1 = px(y + h);
		int r = Math.min(px(radius), Math.min(x1 - x0, y1 - y0) / 2);
		if (r <= 0) {
			gradient(x, y, w, h, top, bottom);
			return;
		}
		float size = r * 2 + 2;
		float[] tx = {0, r / size, (r + 2) / size, 1};
		float[] cx = {x0, x0 + r, x1 - r, x1};
		float[] cy = {y0, y0 + r, y1 - r, y1};
		int[] shade = new int[4];
		for (int i = 0; i < 4; i++) {
			shade[i] = top == bottom ? top : Palette.mix(top, bottom, (cy[i] - y0) / (y1 - y0));
		}
		for (int row = 0; row < 3; row++) {
			for (int column = 0; column < 3; column++) {
				if (cx[column + 1] > cx[column] && cy[row + 1] > cy[row] && (stroke == 0 || row != 1 || column != 1)) {
					quad(cx[column], cy[row], cx[column + 1], cy[row + 1],
						tx[column], tx[row], tx[column + 1], tx[row + 1], shade[row], shade[row + 1]);
				}
			}
		}
		flush(Textures.corner(r, stroke).setup());
	}

	public void glow(float centerX, float centerY, float radius, int color) {
		quad(px(centerX - radius), px(centerY - radius), px(centerX + radius), px(centerY + radius), 0, 0, 1, 1, color, color);
		flush(Textures.glow().setup());
	}

	/** Many small squares at once. Four floats each: x, y, side, opacity. */
	public void squares(float[] data, int color) {
		for (int i = 0; i + 3 < data.length; i += 4) {
			int side = Math.max(1, px(data[i + 2]));
			int x = px(data[i]);
			int y = px(data[i + 1]);
			int shade = Palette.fade(color, data[i + 3]);
			quad(x, y, x + side, y + side, 0, 0, 0, 0, shade, shade);
		}
		flush(TextureSetup.noTexture());
	}

	/** Many upright bars at once, each fading from one colour to the other. Five floats each: x, y, width, height, opacity. */
	public void bars(float[] data, int top, int bottom) {
		for (int i = 0; i + 4 < data.length; i += 5) {
			int x = px(data[i]);
			int y = px(data[i + 1]);
			quad(x, y, x + Math.max(1, px(data[i + 2])), y + Math.max(1, px(data[i + 3])), 0, 0, 0, 0,
				Palette.fade(top, data[i + 4]), Palette.fade(bottom, data[i + 4]));
		}
		flush(TextureSetup.noTexture());
	}

	public void crescent(float centerX, float centerY, float radius, int color) {
		int r = Math.max(4, px(radius));
		int x = px(centerX) - r;
		int y = px(centerY) - r;
		quad(x, y, x + r * 2, y + r * 2, 0, 0, 1, 1, color, color);
		flush(Textures.crescent(r).setup());
	}

	public void icon(Icon icon, float centerX, float centerY, float size, int color) {
		int pixels = Math.max(6, px(size));
		Face.Sheet sheet = Face.ICONS.sheet(pixels);
		Face.Glyph glyph = sheet.glyphs().get(icon.codePoint);
		float x = Math.round(centerX * unit - glyph.width() / 2.0F);
		float y = Math.round(centerY * unit - glyph.height() / 2.0F);
		glyph(sheet, glyph, x, y, color);
		flush(sheet.setup());
	}

	private void glyph(Face.Sheet sheet, Face.Glyph glyph, float x, float y, int color) {
		float sheetWidth = sheet.size();
		float sheetHeight = sheet.texture().height();
		quad(x, y, x + glyph.width(), y + glyph.height(),
			glyph.u() / sheetWidth, glyph.v() / sheetHeight,
			(glyph.u() + glyph.width()) / sheetWidth, (glyph.v() + glyph.height()) / sheetHeight, color, color);
	}

	private int textPixels(float size) {
		return Math.max(9, px(size));
	}

	public float textWidth(Face face, float size, String text) {
		int pixels = textPixels(size);
		if (!Face.covers(text)) {
			return Minecraft.getInstance().font.width(text) * gameFontScale(pixels) * guiScale / unit;
		}
		Face.Sheet sheet = face.sheet(pixels);
		float total = 0;
		for (int i = 0; i < text.length(); i++) {
			total += sheet.glyphs().get((int) text.charAt(i)).advance();
		}
		return total / unit;
	}

	/** Text centred on {@code middleY}, starting at {@code x}. */
	public void text(Face face, float size, String text, float x, float middleY, int color) {
		int pixels = textPixels(size);
		if (!Face.covers(text)) {
			gameText(text, pixels, x, middleY, color);
			return;
		}
		Face.Sheet sheet = face.sheet(pixels);
		float pen = Math.round(x * unit);
		float baseline = Math.round(middleY * unit + sheet.ascent() - sheet.height() / 2.0F);
		for (int i = 0; i < text.length(); i++) {
			Face.Glyph glyph = sheet.glyphs().get((int) text.charAt(i));
			if (glyph.width() > 0) {
				glyph(sheet, glyph, Math.round(pen) + glyph.left(), baseline + glyph.top(), color);
			}
			pen += glyph.advance();
		}
		flush(sheet.setup());
	}

	/** The nearest place that falls on a whole pixel of the screen. */
	public float snap(float design) {
		return px(design) / unit;
	}

	/** Text in the game's own font, one of its pixels to a unit, from its top left corner. */
	public void pixelText(String text, float x, float y, int color) {
		graphics.pose().pushMatrix();
		graphics.pose().translate(guiExact(x), guiExact(y));
		graphics.pose().scale(unit / guiScale, unit / guiScale);
		graphics.text(Minecraft.getInstance().font, text, 0, 0, alpha >= 1.0F ? color : Palette.fade(color, alpha), false);
		graphics.pose().popMatrix();
	}

	public int pixelWidth(String text) {
		return Minecraft.getInstance().font.width(text);
	}

	/** The text, cut off with an ellipsis where it would run past {@code maxWidth} in the game's font. */
	public String fitPixels(String text, int maxWidth) {
		Font font = Minecraft.getInstance().font;
		return font.width(text) <= maxWidth ? text
			: font.plainSubstrByWidth(text, maxWidth - font.width("…")).stripTrailing() + "…";
	}

	private float gameFontScale(int pixels) {
		return pixels / 9.0F / guiScale;
	}

	private void gameText(String text, int pixels, float x, float middleY, int color) {
		Font font = Minecraft.getInstance().font;
		float scale = gameFontScale(pixels);
		graphics.pose().pushMatrix();
		graphics.pose().translate(x * unit / guiScale, middleY * unit / guiScale - 4.5F * scale);
		graphics.pose().scale(scale, scale);
		graphics.text(font, text, 0, 0, alpha >= 1.0F ? color : Palette.fade(color, alpha), false);
		graphics.pose().popMatrix();
	}

	public void centered(Face face, float size, String text, float centerX, float middleY, int color) {
		text(face, size, text, centerX - textWidth(face, size, text) / 2, middleY, color);
	}

	public void right(Face face, float size, String text, float rightX, float middleY, int color) {
		text(face, size, text, rightX - textWidth(face, size, text), middleY, color);
	}

	/** The text, cut off with an ellipsis where it would run past {@code maxWidth}. */
	public String fit(Face face, float size, String text, float maxWidth) {
		if (textWidth(face, size, text) <= maxWidth) {
			return text;
		}
		int end = text.length();
		while (end > 0 && textWidth(face, size, text.substring(0, end).stripTrailing() + "…") > maxWidth) {
			end = text.offsetByCodePoints(end, -1);
		}
		return text.substring(0, end).stripTrailing() + "…";
	}

	/** The text in lines of at most {@code maxWidth}; the last one ends in an ellipsis when there is more. */
	public List<String> wrap(Face face, float size, String text, float maxWidth, int maxLines) {
		List<String> lines = new ArrayList<>();
		for (String paragraph : text.split("\n")) {
			String rest = paragraph.strip();
			while (!rest.isEmpty()) {
				if (lines.size() == maxLines - 1 || textWidth(face, size, rest) <= maxWidth) {
					lines.add(fit(face, size, rest, maxWidth));
					rest = "";
				} else {
					int end = rest.length();
					while (end > 1 && textWidth(face, size, rest.substring(0, end)) > maxWidth) {
						int space = rest.lastIndexOf(' ', end - 1);
						end = space > 0 ? space : rest.offsetByCodePoints(end, -1);
					}
					lines.add(rest.substring(0, end).stripTrailing());
					rest = rest.substring(end).stripLeading();
				}
				if (lines.size() == maxLines) {
					return lines;
				}
			}
		}
		return lines;
	}

	/** A whole picture of the client's own, which the game doesn't know by a name. */
	public void image(Texture texture, float x, float y, float w, float h) {
		quad(px(x), px(y), px(x + w), px(y + h), 0, 0, 1, 1, -1, -1);
		flush(texture.setup());
	}

	public void image(Identifier texture, float x, float y, float w, float h) {
		image(texture, x, y, w, h, 0, 0, 1, 1, false);
	}

	public void image(
		Identifier texture, float x, float y, float w, float h, float u0, float v0, float u1, float v1, boolean smooth
	) {
		quad(px(x), px(y), px(x + w), px(y + h), u0, v0, u1, v1, -1, -1);
		flush(Texture.setup(texture, smooth ? FilterMode.LINEAR : FilterMode.NEAREST));
	}

	/**
	 * A block as it lies in the inventory, drawn from the textures the player uses.
	 * The quads go from the back to the front. Without any, its particle is shown flat.
	 */
	public void block(BlockState state, float centerX, float centerY, float size) {
		Minecraft minecraft = Minecraft.getInstance();
		BlockStateModelSet models = minecraft.getModelManager().getBlockStateModelSet();
		List<BlockStateModelPart> parts = new ArrayList<>();
		models.get(state).collectParts(RandomSource.create(42), parts);
		List<BakedQuad> quads = new ArrayList<>();
		for (BlockStateModelPart part : parts) {
			quads.addAll(part.getQuads(Direction.UP));
			quads.addAll(part.getQuads(Direction.SOUTH));
			quads.addAll(part.getQuads(Direction.EAST));
			quads.addAll(part.getQuads(null));
		}
		if (quads.isEmpty()) {
			TextureAtlasSprite sprite = models.getParticleMaterial(state).sprite();
			float side = size * 0.8F;
			image(TextureAtlas.LOCATION_BLOCKS, centerX - side / 2, centerY - side / 2, side, side,
				sprite.getU0(), sprite.getV0(), sprite.getU1(), sprite.getV1(), false);
			return;
		}
		quads.sort(Comparator.comparingDouble(Canvas::nearness));
		float scale = size * unit / 2;
		for (BakedQuad quad : quads) {
			int tint = 0xFFFFFFFF;
			if (quad.materialInfo().isTinted()) {
				BlockTintSource source = minecraft.getBlockColors().getTintSource(state, quad.materialInfo().tintIndex());
				if (source != null) {
					tint = 0xFF000000 | source.color(state);
				}
			}
			float shade = switch (quad.direction()) {
				case UP -> 1;
				case SOUTH, NORTH -> 0.8F;
				default -> 0.62F;
			};
			int color = Palette.mix(0xFF000000, tint, shade);
			reserve();
			for (int i = 0; i < BakedQuad.VERTEX_COUNT; i++) {
				Vector3fc corner = quad.position(i);
				long uv = quad.packedUV(i);
				float right = (corner.x() - corner.z()) * 0.866F;
				float down = (corner.x() + corner.z()) / 2 - corner.y();
				vertex(centerX * unit + right * scale, centerY * unit + down * scale, UVPair.unpackU(uv), UVPair.unpackV(uv), color);
			}
		}
		flush(Texture.setup(TextureAtlas.LOCATION_BLOCKS, FilterMode.NEAREST));
	}

	private static float nearness(BakedQuad quad) {
		float sum = 0;
		for (int i = 0; i < BakedQuad.VERTEX_COUNT; i++) {
			Vector3fc corner = quad.position(i);
			sum += corner.x() + corner.y() + corner.z();
		}
		return sum;
	}

	/** A picture with rounded corners, cut row by row. An outline over it smooths the steps. */
	public void roundedImage(Identifier texture, float x, float y, float w, float h, float radius) {
		int x0 = px(x);
		int y0 = px(y);
		int x1 = px(x + w);
		int y1 = px(y + h);
		int r = Math.min(px(radius), Math.min(x1 - x0, y1 - y0) / 2);
		float width = x1 - x0;
		float height = y1 - y0;
		for (int row = 0; row < r; row++) {
			float rise = r - row - 0.5F;
			int inset = Math.round(r - (float) Math.sqrt(r * r - rise * rise));
			float u = inset / width;
			quad(x0 + inset, y0 + row, x1 - inset, y0 + row + 1, u, row / height, 1 - u, (row + 1) / height, -1, -1);
			quad(x0 + inset, y1 - row - 1, x1 - inset, y1 - row, u, 1 - (row + 1) / height, 1 - u, 1 - row / height, -1, -1);
		}
		quad(x0, y0 + r, x1, y1 - r, 0, r / height, 1, 1 - r / height, -1, -1);
		flush(Texture.setup(texture, FilterMode.NEAREST));
	}

	public void face(Identifier skin, float x, float y, float size) {
		image(skin, x, y, size, size, 8 / 64.0F, 8 / 64.0F, 16 / 64.0F, 16 / 64.0F, false);
		image(skin, x, y, size, size, 40 / 64.0F, 8 / 64.0F, 48 / 64.0F, 16 / 64.0F, false);
	}

	public void clip(float x, float y, float w, float h, Runnable content) {
		graphics.enableScissor(
			(int) Math.floor(x * unit / guiScale), (int) Math.floor(y * unit / guiScale),
			(int) Math.ceil((x + w) * unit / guiScale), (int) Math.ceil((y + h) * unit / guiScale));
		content.run();
		graphics.disableScissor();
	}

	/** Design units to the game's own GUI units, for the vanilla things drawn in between. */
	public int gui(float design) {
		return Math.round(design * unit / guiScale);
	}

	public float guiExact(float design) {
		return design * unit / guiScale;
	}

	public @Nullable ScreenRectangle scissor() {
		return graphics.scissorStack.peek();
	}
}
