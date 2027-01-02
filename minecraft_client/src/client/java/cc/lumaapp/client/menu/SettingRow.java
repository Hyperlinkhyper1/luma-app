package cc.lumaapp.client.menu;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import com.mojang.blaze3d.platform.InputConstants;
import java.util.List;
import java.util.Locale;
import java.util.Objects;
import java.util.Optional;
import java.util.function.BooleanSupplier;
import java.util.function.Consumer;
import java.util.function.DoubleConsumer;
import java.util.function.DoubleFunction;
import java.util.function.DoubleSupplier;
import java.util.function.Function;
import java.util.function.IntConsumer;
import java.util.function.IntSupplier;
import java.util.function.Supplier;
import net.minecraft.client.KeyMapping;
import net.minecraft.client.Minecraft;
import net.minecraft.client.OptionInstance;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.network.chat.CommonComponents;
import net.minecraft.network.chat.Component;
import net.minecraft.network.chat.contents.TranslatableContents;
import org.jspecify.annotations.Nullable;

/** One line of the settings: a name on the left and something to change it with on the right. */
abstract class SettingRow {
	static final float HEIGHT = 54;
	private static final float GAP = 6;
	private static final float CONTROL = 300;

	final String id;
	final Component label;

	SettingRow(String id, Component label) {
		this.id = id;
		this.label = label;
	}

	String name() {
		return label.getString();
	}

	float height() {
		return HEIGHT + GAP;
	}

	/** What the bar under the list says about it. */
	String help() {
		return "";
	}

	boolean enabled() {
		return true;
	}

	boolean isDefault() {
		return true;
	}

	void reset() {
	}

	boolean matches(String query) {
		return name().toLowerCase(Locale.ROOT).contains(query);
	}

	abstract void control(Ui ui, float right, float middle);

	/** How wide the control is, so the name stays clear of it. */
	float controlWidth() {
		return CONTROL;
	}

	/** Makes the whole row clickable where that is what it does. */
	float press(Ui ui, float x, float y, float w) {
		return ui.hovering(x, y, w, HEIGHT) ? 0.5F : 0;
	}

	void draw(Ui ui, float x, float y, float w) {
		Canvas c = ui.c;
		boolean on = enabled();
		float hover = on ? press(ui, x, y, w) : 0;
		c.rounded(x, y, w, HEIGHT, 12, Palette.mix(0x12FFFFFF, 0x26FFFFFF, hover));
		float middle = y + HEIGHT / 2;
		String name = name();
		float room = w - controlWidth() - 84;
		c.text(Face.MEDIUM, 17, c.fit(Face.MEDIUM, 17, name, room), x + 18, middle, on ? Palette.TEXT : Palette.TEXT_MUTED);
		if (!on) {
			c.alpha(0.4F);
			ui.shut(() -> control(ui, x + w - 16, middle));
			c.alpha(1);
			return;
		}
		control(ui, x + w - 16, middle);
		if (!isDefault()) {
			ui.iconButton("reset " + id, Icon.RESET, I18n.get("luma_client.options.reset"),
				x + w - 16 - controlWidth() - 26, middle, 32, 18, true, this::reset);
		}
	}

	private static void save() {
		Minecraft.getInstance().options.save();
	}

	private static String translate(String key, Object... values) {
		return I18n.get("luma_client." + key, values);
	}

	static Component own(String key, Object... values) {
		return Component.translatable("luma_client." + key, values);
	}

	/** A heading between the rows. */
	static final class Heading extends SettingRow {
		Heading(Component label) {
			super("heading " + label.getString(), label);
		}

		@Override
		float height() {
			return 46;
		}

		@Override
		boolean matches(String query) {
			return false;
		}

		@Override
		void control(Ui ui, float right, float middle) {
		}

		@Override
		void draw(Ui ui, float x, float y, float w) {
			ui.c.text(Face.BOLD, 17, ui.c.fit(Face.BOLD, 17, label.getString(), w - 8), x + 4, y + 26, Palette.ACCENT);
		}
	}

	/** Opens something. */
	static final class Link extends SettingRow {
		private final Icon icon;
		private final Runnable action;
		private final @Nullable Component help;
		private final BooleanSupplier enabled;

		Link(String id, Icon icon, Component label, @Nullable Component help, BooleanSupplier enabled, Runnable action) {
			super(id, label);
			this.icon = icon;
			this.help = help;
			this.enabled = enabled;
			this.action = action;
		}

		Link(String id, Icon icon, Component label, @Nullable Component help, Runnable action) {
			this(id, icon, label, help, () -> true, action);
		}

		@Override
		String help() {
			return help == null ? "" : help.getString();
		}

		@Override
		boolean enabled() {
			return enabled.getAsBoolean();
		}

		@Override
		float controlWidth() {
			return 40;
		}

		@Override
		float press(Ui ui, float x, float y, float w) {
			return ui.area(id, label.getString(), x, y, w, HEIGHT, action);
		}

		@Override
		void control(Ui ui, float right, float middle) {
			ui.c.icon(icon, right - 14, middle, 21, Palette.TEXT_SECONDARY);
		}
	}

	/** One of luma's own switches. */
	static final class Switch extends SettingRow {
		private final BooleanSupplier value;
		private final Runnable flip;

		Switch(String id, Component label, BooleanSupplier value, Runnable flip) {
			super(id, label);
			this.value = value;
			this.flip = flip;
		}

		@Override
		float controlWidth() {
			return 60;
		}

		@Override
		float press(Ui ui, float x, float y, float w) {
			return ui.area(id, label.getString(), x, y, w, HEIGHT, flip);
		}

		@Override
		void control(Ui ui, float right, float middle) {
			ui.knob(id, right - 44, middle, value.getAsBoolean());
		}
	}

	/** One of luma's own amounts. */
	static final class Amount extends SettingRow {
		private final double least;
		private final double most;
		private final double normal;
		private final DoubleSupplier value;
		private final DoubleConsumer change;
		private final Runnable save;
		private final DoubleFunction<String> text;

		Amount(
			String id, Component label, double least, double most, double normal,
			DoubleSupplier value, DoubleConsumer change, Runnable save, DoubleFunction<String> text
		) {
			super(id, label);
			this.least = least;
			this.most = most;
			this.normal = normal;
			this.value = value;
			this.change = change;
			this.save = save;
			this.text = text;
		}

		@Override
		boolean isDefault() {
			return Math.abs(value.getAsDouble() - normal) < 0.005;
		}

		@Override
		void reset() {
			change.accept(normal);
			save.run();
		}

		@Override
		void control(Ui ui, float right, float middle) {
			double now = value.getAsDouble();
			slide(ui, id, label.getString(), text.apply(now), right, middle, (now - least) / (most - least),
				at -> change.accept(Math.round((least + at * (most - least)) * 20) / 20.0), save,
				step -> {
					change.accept(Math.clamp(now + step * 0.05, least, most));
					save.run();
				});
		}
	}

	private static void slide(
		Ui ui, String id, String label, String text, float right, float middle, double at, DoubleConsumer moved, Runnable done, IntConsumer nudge
	) {
		ui.c.right(Face.REGULAR, 16, ui.c.fit(Face.REGULAR, 16, text, 112), right - CONTROL + 112, middle, Palette.TEXT_SECONDARY);
		ui.slider(id, label, right - CONTROL + 134, middle, CONTROL - 144, at, moved, done, nudge);
	}

	/** A row of colours. */
	/** A row of colours. 0 stands for several at once. */
	static final class Colors extends SettingRow {
		private final int[] colors;
		private final IntSupplier value;
		private final IntConsumer change;

		Colors(String id, Component label, int[] colors, IntSupplier value, IntConsumer change) {
			super(id, label);
			this.colors = colors;
			this.value = value;
			this.change = change;
		}

		@Override
		void control(Ui ui, float right, float middle) {
			for (int i = 0; i < colors.length; i++) {
				int index = i;
				float x = right - 18 - (colors.length - 1 - i) * 42;
				float hover = ui.area(id + " " + i, label.getString() + " " + (i + 1), x - 18, middle - 18, 36, 36, () -> change.accept(index));
				boolean chosen = Math.floorMod(value.getAsInt(), colors.length) == i;
				if (colors[i] == 0) {
					ui.c.rounded(x - 11, middle - 11, 22, 22, 11, 0xFFFF8080, 0xFF7FDCFF);
				} else {
					ui.c.rounded(x - 11, middle - 11, 22, 22, 11, colors[i]);
				}
				ui.c.outline(x - 16, middle - 16, 32, 32, 16, 2,
					chosen ? Palette.TEXT : Palette.fade(0x80FFFFFF, hover));
			}
		}
	}

	/** One of luma's own choices out of a few. The first one is the default, and may be null. */
	static final class Choice<T> extends SettingRow {
		private final Component help;
		private final List<T> all;
		private final Supplier<T> value;
		private final Consumer<T> change;
		private final Function<T, String> text;

		Choice(String id, Component label, Component help, List<T> all, Supplier<T> value, Consumer<T> change, Function<T, String> text) {
			super(id, label);
			this.help = help;
			this.all = all;
			this.value = value;
			this.change = change;
			this.text = text;
		}

		@Override
		String help() {
			return help.getString();
		}

		@Override
		boolean matches(String query) {
			return super.matches(query) || all.stream().anyMatch(each -> text.apply(each).toLowerCase(Locale.ROOT).contains(query));
		}

		@Override
		boolean isDefault() {
			return value.get() == all.getFirst();
		}

		@Override
		void reset() {
			change.accept(all.getFirst());
		}

		@Override
		void control(Ui ui, float right, float middle) {
			ui.choice(id, label.getString(), text.apply(value.get()), right - CONTROL, middle, CONTROL,
				step -> change.accept(all.get(Math.floorMod(all.indexOf(value.get()) + step, all.size()))));
		}
	}

	/** One of the game's options, whatever kind of value it has. */
	static final class Option<T> extends SettingRow {
		private final OptionInstance<T> option;
		private final BooleanSupplier enabled;
		private final boolean onOff;
		private @Nullable T pending;

		Option(OptionInstance<T> option, BooleanSupplier enabled) {
			super(id(option), option.caption);
			this.option = option;
			this.enabled = enabled;
			this.onOff = option.get() instanceof Boolean
				&& valueText(cast(Boolean.TRUE)).equals(CommonComponents.OPTION_ON.getString());
		}

		private static String id(OptionInstance<?> option) {
			return "option " + (option.caption.getContents() instanceof TranslatableContents key
				? key.getKey() : option.caption.getString());
		}

		@SuppressWarnings("unchecked")
		private T cast(Object value) {
			return (T) value;
		}

		/** The game never translated the names of a few options, and only has them in front of the value. */
		@Override
		String name() {
			String name = option.caption.getString();
			if (option.caption.getContents() instanceof TranslatableContents key && name.equals(key.getKey())) {
				String text = option.toString.apply(option.get()).getString();
				int colon = Math.max(text.indexOf(':'), text.indexOf('：'));
				return colon > 0 ? text.substring(0, colon).strip() : text;
			}
			return name;
		}

		/** Sliders put their own name in front of the value; that is already on the left here. */
		private String valueText(T value) {
			String text = option.toString.apply(value).getString();
			String name = name();
			if (!text.startsWith(name) || text.length() == name.length()) {
				return text;
			}
			String rest = text.substring(name.length()).stripLeading();
			return rest.startsWith(":") || rest.startsWith("：") ? rest.substring(1).strip() : text;
		}

		private T shown() {
			return pending != null ? pending : option.get();
		}

		@Override
		boolean enabled() {
			return enabled.getAsBoolean();
		}

		@Override
		boolean isDefault() {
			return Objects.equals(shown(), option.initialValue);
		}

		@Override
		void reset() {
			apply(option.initialValue);
		}

		private void apply(T value) {
			pending = null;
			option.set(value);
			save();
		}

		@Override
		String help() {
			var tooltip = option.tooltip.apply(shown());
			return tooltip == null ? "" : tooltip.narration.getString();
		}

		@Override
		boolean matches(String query) {
			return super.matches(query) || help().toLowerCase(Locale.ROOT).contains(query);
		}

		@Override
		float controlWidth() {
			return onOff ? 60 : CONTROL;
		}

		@Override
		float press(Ui ui, float x, float y, float w) {
			return onOff
				? ui.area(id, name(), x, y, w, HEIGHT, () -> apply(cast(!(Boolean) option.get())))
				: super.press(ui, x, y, w);
		}

		@Override
		void control(Ui ui, float right, float middle) {
			if (onOff) {
				ui.knob(id, right - 44, middle, (Boolean) option.get());
			} else if (option.values() instanceof OptionInstance.CycleableValueSet<T> set) {
				ui.choice(id, name(), valueText(option.get()), right - CONTROL, middle, CONTROL, step -> {
					List<T> all = set.valueListSupplier().getSelectedList();
					if (!all.isEmpty()) {
						apply(all.get(Math.floorMod(all.indexOf(option.get()) + step, all.size())));
					}
				});
			} else if (option.values() instanceof OptionInstance.SliderableValueSet<T> set) {
				slide(ui, id, name(), valueText(shown()), right, middle, set.toSliderValue(shown()),
					at -> {
						T value = set.fromSliderValue(at);
						if (set.applyValueImmediately()) {
							option.set(value);
						} else {
							pending = value;
						}
					},
					() -> apply(shown()),
					step -> apply(next(set, option.get(), step)));
			} else {
				ui.c.right(Face.REGULAR, 16, valueText(option.get()), right, middle, Palette.TEXT_SECONDARY);
			}
		}

		private T next(OptionInstance.SliderableValueSet<T> set, T now, int step) {
			Optional<T> next = step > 0 ? set.next(now) : set.previous(now);
			if (next.isPresent()) {
				return set.validateValue(next.get()).orElse(now);
			}
			return set.fromSliderValue(Math.clamp(set.toSliderValue(now) + step * 0.02, 0, 1));
		}
	}

	/** A key and what it does. */
	static final class Key extends SettingRow {
		interface Catcher {
			@Nullable KeyMapping waiting();

			void waitFor(@Nullable KeyMapping key);
		}

		private final KeyMapping key;
		private final Catcher catcher;

		Key(KeyMapping key, Catcher catcher) {
			super("key " + key.getName(), Component.translatable(key.getName()));
			this.key = key;
			this.catcher = catcher;
		}

		/** Other things on the same key, found the way the game does. */
		private String shared() {
			if (key.isUnbound()) {
				return "";
			}
			StringBuilder names = new StringBuilder();
			for (KeyMapping other : Minecraft.getInstance().options.keyMappings) {
				if (other != key && key.same(other) && (!other.isDefault() || !key.isDefault())) {
					names.append(names.isEmpty() ? "" : ", ").append(I18n.get(other.getName()));
				}
			}
			return names.toString();
		}

		@Override
		String help() {
			String shared = shared();
			return shared.isEmpty() ? translate("options.keys.help") : I18n.get("controls.keybinds.duplicateKeybinds", shared);
		}

		@Override
		boolean matches(String query) {
			return super.matches(query) || key.getTranslatedKeyMessage().getString().toLowerCase(Locale.ROOT).equals(query);
		}

		@Override
		boolean isDefault() {
			return key.isDefault();
		}

		@Override
		void reset() {
			catcher.waitFor(null);
			key.setKey(key.getDefaultKey());
			KeyMapping.resetMapping();
			save();
		}

		@Override
		float controlWidth() {
			return 220;
		}

		@Override
		void control(Ui ui, float right, float middle) {
			boolean waiting = catcher.waiting() == key;
			float hover = ui.area(id, label.getString(), right - 220, middle - 19, 220, 38, () -> catcher.waitFor(waiting ? null : key));
			ui.c.rounded(right - 220, middle - 19, 220, 38, 10, waiting ? Palette.ACCENT_SUBTLE : Palette.mix(0x1FFFFFFF, 0x38FFFFFF, hover));
			int color = Palette.TEXT;
			if (waiting) {
				ui.c.outline(right - 220, middle - 19, 220, 38, 10, 1.5F, Palette.ACCENT);
				color = Palette.ACCENT;
			} else if (key.isUnbound()) {
				color = Palette.TEXT_MUTED;
			} else if (!shared().isEmpty()) {
				color = Palette.DANGER;
			}
			String text = waiting ? translate("options.keys.press") : key.getTranslatedKeyMessage().getString();
			ui.c.centered(Face.MEDIUM, 16, ui.c.fit(Face.MEDIUM, 16, text, 200), right - 110, middle, color);
		}

		static void bind(KeyMapping key, InputConstants.Key to) {
			key.setKey(to);
			KeyMapping.resetMapping();
			save();
			LumaClient.LOGGER.debug("{} is now on {}", key.getName(), to);
		}
	}

	/** One of a list of which exactly one is chosen, such as the languages. */
	static final class Pick extends SettingRow {
		private final BooleanSupplier chosen;
		private final Runnable choose;

		Pick(String id, Component label, BooleanSupplier chosen, Runnable choose) {
			super(id, label);
			this.chosen = chosen;
			this.choose = choose;
		}

		@Override
		float controlWidth() {
			return 40;
		}

		@Override
		float press(Ui ui, float x, float y, float w) {
			return ui.area(id, label.getString(), x, y, w, HEIGHT, chosen.getAsBoolean() ? () -> { } : choose);
		}

		@Override
		void control(Ui ui, float right, float middle) {
			if (chosen.getAsBoolean()) {
				ui.c.icon(Icon.CHECK, right - 14, middle, 23, Palette.ACCENT);
			}
		}
	}
}
