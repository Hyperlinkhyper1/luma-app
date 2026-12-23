package cc.lumaapp.client.widget;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.ui.Palette;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.ActiveTextCollector;
import net.minecraft.client.gui.Font;
import net.minecraft.client.gui.components.AbstractWidget;
import net.minecraft.client.gui.components.TabButton;
import net.minecraft.network.chat.Component;
import net.minecraft.network.chat.FontDescription;
import net.minecraft.network.chat.contents.TranslatableContents;
import net.minecraft.util.FormattedCharSequence;
import org.jspecify.annotations.Nullable;

/** The words on the game's widgets, in luma's font. */
public final class Labels {
	private static final int SHARPEST = 8;
	static final int INSET = 8;
	private static final int GAP = 6;
	private static final int ABOVE_TRACK = 6;
	private static final FontDescription[] FONTS = new FontDescription[SHARPEST];
	private static boolean inList;

	static {
		for (int i = 0; i < SHARPEST; i++) {
			FONTS[i] = new FontDescription.Resource(LumaClient.id("ui_" + (i + 1)));
		}
	}

	private Labels() {
	}

	/** An option as the game words it, "name: value", taken apart again. */
	private record Option(Component name, Component value, @Nullable Boolean on) {
	}

	/** The same text in luma's font, unless it asks for a font of its own. */
	public static Component styled(Component text) {
		if (!ClientConfig.get().widgets || !FontDescription.DEFAULT.equals(text.getStyle().getFont())) {
			return text;
		}
		return text.copy().withStyle(style -> style.withFont(font()).withoutShadow());
	}

	/** Writes a widget's label. False leaves it to the game. */
	public static boolean draw(AbstractWidget widget, ActiveTextCollector output, Component message, int margin) {
		if (!ClientConfig.get().widgets) {
			return false;
		}
		int left = widget.getX();
		int right = left + widget.getWidth();
		int top = widget.getY();
		int bottom = top + widget.getHeight();
		boolean plate = Skin.isPlate(left, top, widget.getWidth(), widget.getHeight());
		boolean slider = plate && Skin.isSlider();
		Option option = plate ? option(message) : null;
		if (slider) {
			bottom -= ABOVE_TRACK;
			if (option != null) {
				option = new Option(option.name, option.value, null);
			}
		}
		if (option != null) {
			Font font = Minecraft.getInstance().font;
			Component name = styled(option.name);
			int color = widget.isActive() ? Palette.ACCENT : Palette.TEXT_MUTED;
			Component value = styled(option.value.copy().withStyle(style -> style.withColor(color & 0xFFFFFF)));
			if (!widget.isActive()) {
				name = name.copy().withStyle(style -> style.withColor(Palette.TEXT_MUTED & 0xFFFFFF));
			}
			int valueWidth = option.on != null ? Skin.SWITCH_WIDTH : font.width(value);
			int nameEnd = right - INSET - valueWidth - GAP;
			if (option.on != null && nameEnd - left - INSET >= Skin.SWITCH_WIDTH
				|| font.width(name) <= nameEnd - left - INSET) {
				output.acceptScrolling(name, left + INSET, left + INSET, nameEnd, top, bottom);
				if (option.on != null) {
					Skin.toggle(right - INSET - Skin.SWITCH_WIDTH, (top + bottom) / 2.0F, option.on, widget.isActive());
				} else {
					output.acceptScrolling(value, right - INSET, right - INSET - valueWidth, right - INSET, top, bottom);
				}
				return true;
			}
		}
		output.acceptScrollingWithDefaultCenter(styled(message), left + margin, right - margin, top, bottom);
		return true;
	}

	public static boolean tab(TabButton tab, ActiveTextCollector output) {
		if (!ClientConfig.get().widgets) {
			return false;
		}
		Component label = styled(tab.getMessage());
		if (tab.isSelected()) {
			label = label.copy().withStyle(style -> style.withColor(Palette.ACCENT & 0xFFFFFF));
		}
		output.acceptScrollingWithDefaultCenter(label, tab.getX() + 4, tab.getRight() - 4, tab.getY(), tab.getBottom());
		return true;
	}

	/** Between these two, everything written is part of a list's rows. */
	public static void listRows(boolean started) {
		inList = started;
	}

	/** A row's text in luma's font. Anything outside a list comes back as it was. */
	public static FormattedCharSequence row(FormattedCharSequence text) {
		if (!inList || !ClientConfig.get().widgets) {
			return text;
		}
		FontDescription font = font();
		return sink -> text.accept((index, style, character) -> sink.accept(index,
			FontDescription.DEFAULT.equals(style.getFont()) ? style.withFont(font).withoutShadow() : style, character));
	}

	public static boolean inList() {
		return inList && ClientConfig.get().widgets;
	}

	private static FontDescription font() {
		return FONTS[Math.clamp(Minecraft.getInstance().getWindow().getGuiScale(), 1, SHARPEST) - 1];
	}

	private static @Nullable Option option(Component message) {
		if (!(message.getContents() instanceof TranslatableContents text) || text.getArgs().length != 2
			|| !message.getSiblings().isEmpty()) {
			return null;
		}
		String format = switch (text.getKey()) {
			case "options.generic_value" -> "%s";
			case "options.percent_value" -> "%s%%";
			case "options.percent_add_value" -> "+%s%%";
			case "options.pixel_value" -> "%spx";
			default -> null;
		};
		if (format == null || !(text.getArgs()[0] instanceof Component name)) {
			return null;
		}
		Object given = text.getArgs()[1];
		if (!format.equals("%s") || !(given instanceof Component value)) {
			String shown = given instanceof Component part ? part.getString() : String.valueOf(given);
			return new Option(name, Component.literal(String.format(format, shown)), null);
		}
		Boolean on = null;
		if (value.getContents() instanceof TranslatableContents state) {
			on = switch (state.getKey()) {
				case "options.on" -> Boolean.TRUE;
				case "options.off" -> Boolean.FALSE;
				default -> null;
			};
		}
		return new Option(name, value, on);
	}
}
