package cc.lumaapp.client.menu;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.hud.HudModule;
import cc.lumaapp.client.hud.Zoom;
import cc.lumaapp.client.mc.Game;
import cc.lumaapp.client.scene.Season;
import cc.lumaapp.client.scene.Weather;
import cc.lumaapp.client.screenshot.ScreenshotSize;
import cc.lumaapp.client.ui.Icon;
import com.mojang.blaze3d.platform.Window;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.function.BooleanSupplier;
import net.minecraft.client.KeyMapping;
import net.minecraft.client.Minecraft;
import net.minecraft.client.OptionInstance;
import net.minecraft.client.Options;
import net.minecraft.client.TextureFilteringMethod;
import net.minecraft.client.gui.screens.CreditsAndAttributionScreen;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.gui.screens.options.AccessibilityOptionsScreen;
import net.minecraft.client.gui.screens.options.ChatOptionsScreen;
import net.minecraft.client.gui.screens.options.FontOptionsScreen;
import net.minecraft.client.gui.screens.options.MouseSettingsScreen;
import net.minecraft.client.gui.screens.options.OnlineOptionsScreen;
import net.minecraft.client.gui.screens.options.VideoSettingsScreen;
import net.minecraft.client.gui.screens.options.controls.ControlsScreen;
import net.minecraft.client.gui.screens.telemetry.TelemetryInfoScreen;
import net.minecraft.client.resources.language.LanguageManager;
import net.minecraft.network.chat.Component;
import net.minecraft.sounds.SoundSource;
import net.minecraft.world.entity.player.PlayerModelPart;
import net.minecraft.world.flag.FeatureFlags;

/**
 * The pages of the settings. The lists of options come from the game's own
 * screens, so each version, and a mod that adds one, brings its own.
 */
public enum SettingsPage {
	LUMA("luma", Icon.WIDGETS) {
		@Override
		List<SettingRow> rows(SettingsScreen screen) {
			ClientConfig config = ClientConfig.get();
			List<SettingRow> rows = new ArrayList<>();
			rows.add(new SettingRow.Heading(SettingRow.own("options.hud")));
			for (HudModule module : HudModule.values()) {
				ClientConfig.Placement placement = module.placement();
				rows.add(new SettingRow.Switch("module " + module.id, SettingRow.own("hud." + module.id), () -> placement.on, () -> {
					placement.on = !placement.on;
					ClientConfig.save();
				}));
			}
			rows.add(new SettingRow.Amount("hud size", SettingRow.own("options.hud.size"), HudModule.SMALLEST, HudModule.LARGEST, 1,
				() -> config.hudSize, value -> config.hudSize = (float) value, ClientConfig::save, SettingsPage::percent));
			rows.add(new SettingRow.Amount("hud background", SettingRow.own("options.hud.background"), 0, 1, 0.55,
				() -> config.hudBackground, value -> config.hudBackground = (float) value, ClientConfig::save, SettingsPage::percent));
			rows.add(new SettingRow.Colors("hud color", SettingRow.own("options.hud.color"), HudModule.COLORS,
				() -> config.hudColor, value -> {
					config.hudColor = value;
					ClientConfig.save();
				}));
			rows.add(new SettingRow.Link("hud move", Icon.MOVE, SettingRow.own("options.hud.move"), null,
				() -> screen.open(new ClientSettingsScreen(screen))));
			rows.add(new SettingRow.Heading(SettingRow.own("settings.zoom")));
			rows.add(new SettingRow.Switch("zoom", SettingRow.own("settings.zoom"), () -> config.zoom, () -> {
				config.zoom = !config.zoom;
				ClientConfig.save();
			}));
			rows.add(new SettingRow.Amount("zoom strength", SettingRow.own("options.zoom.strength"), Zoom.WEAKEST, Zoom.STRONGEST, 4,
				() -> config.zoomStrength, value -> config.zoomStrength = (float) value, ClientConfig::save,
				value -> String.format(java.util.Locale.ROOT, "%.1f×", value)));
			rows.add(new SettingRow.Heading(SettingRow.own("options.performance")));
			rows.add(new SettingRow.Switch("gpu entities", SettingRow.own("options.gpu_entities"), () -> config.gpuEntities, () -> {
				config.gpuEntities = !config.gpuEntities;
				ClientConfig.save();
			}));
			rows.add(new SettingRow.Heading(SettingRow.own("screenshots")));
			rows.add(new SettingRow.Choice<>("screenshot size", SettingRow.own("options.screenshot_size"),
				SettingRow.own("options.screenshot_size.help"), List.of(ScreenshotSize.values()), () -> config.screenshotSize, size -> {
					config.screenshotSize = size;
					ClientConfig.save();
				}, SettingsPage::sized));
			rows.add(new SettingRow.Heading(SettingRow.own("options.wardrobe")));
			rows.add(new SettingRow.Switch("cosmetics", SettingRow.own("options.cosmetics"), () -> config.cosmetics, () -> {
				config.cosmetics = !config.cosmetics;
				ClientConfig.save();
			}));
			rows.add(new SettingRow.Switch("share cosmetics", SettingRow.own("options.share_cosmetics"), () -> config.shareCosmetics, () -> {
				config.shareCosmetics = !config.shareCosmetics;
				config.takeBackOutfit = !config.shareCosmetics;
				ClientConfig.save();
			}));
			rows.add(new SettingRow.Heading(SettingRow.own("options.menus")));
			rows.add(new SettingRow.Switch("main menu", SettingRow.own("settings.main_menu"), () -> config.mainMenu, () -> {
				config.mainMenu = !config.mainMenu;
				ClientConfig.save();
			}));
			rows.add(new SettingRow.Switch("widgets", SettingRow.own("settings.widgets"), () -> config.widgets, () -> {
				config.widgets = !config.widgets;
				ClientConfig.save();
			}));
			rows.add(new SettingRow.Switch("compact menus", SettingRow.own("options.compact_menus"), () -> config.compactMenus, () -> {
				config.compactMenus = !config.compactMenus;
				ClientConfig.save();
			}));
			rows.add(new SettingRow.Switch("own settings", SettingRow.own("options.own_settings"), () -> config.ownSettings, () -> {
				config.ownSettings = !config.ownSettings;
				ClientConfig.save();
			}));
			List<Season> seasons = new ArrayList<>(Arrays.asList(Season.values()));
			seasons.addFirst(null);
			rows.add(new SettingRow.Choice<>("season", SettingRow.own("options.season"), SettingRow.own("options.season.help"), seasons,
				() -> config.season, season -> {
					config.season = season;
					ClientConfig.save();
				}, season -> season != null ? named("season", season)
					: SettingRow.own("season.automatic", named("season", Season.outside())).getString()));
			rows.add(new SettingRow.Choice<>("weather", SettingRow.own("options.weather"), SettingRow.own("options.weather.help"),
				List.of(Weather.values()), () -> config.weather, weather -> {
					config.weather = weather;
					ClientConfig.save();
				}, weather -> named("weather", weather)));
			return rows;
		}
	},
	VIDEO("video", Icon.SCREEN) {
		@Override
		List<SettingRow> rows(SettingsScreen screen) {
			Options options = options();
			List<SettingRow> rows = new ArrayList<>();
			if (Neighbours.hasSodium()) {
				rows.add(new SettingRow.Link("sodium", Icon.OPEN, SettingRow.own("options.sodium"), SettingRow.own("options.sodium.help"), () -> {
					Screen sodium = Neighbours.sodium(screen);
					if (sodium != null) {
						screen.open(sodium);
					} else {
						screen.openVanilla();
					}
				}));
			}
			rows.add(option(options.fov()));
			rows.add(new SettingRow.Heading(Component.translatable("options.video.display.header")));
			add(rows, VideoSettingsScreen.displayOptions(options));
			rows.add(new SettingRow.Heading(Component.translatable("options.video.quality.header")));
			rows.add(option(options.graphicsPreset()));
			add(rows, VideoSettingsScreen.qualityOptions(options));
			rows.add(new SettingRow.Heading(Component.translatable("options.video.preferences.header")));
			add(rows, VideoSettingsScreen.preferenceOptions(options));
			return rows;
		}
	},
	SOUND("sound", Icon.VOLUME) {
		@Override
		List<SettingRow> rows(SettingsScreen screen) {
			Options options = options();
			List<SettingRow> rows = new ArrayList<>();
			for (SoundSource source : SoundSource.values()) {
				rows.add(option(options.getSoundSourceOptionInstance(source)));
			}
			add(rows, options.soundDevice(), options.showSubtitles(), options.directionalAudio(), options.musicFrequency(), options.musicToast());
			return rows;
		}
	},
	CONTROLS("controls", Icon.GAMEPAD) {
		@Override
		List<SettingRow> rows(SettingsScreen screen) {
			List<SettingRow> rows = new ArrayList<>();
			rows.add(new SettingRow.Heading(SettingRow.own("options.mouse")));
			add(rows, MouseSettingsScreen.options(options()));
			rows.add(new SettingRow.Heading(SettingRow.own("options.moving")));
			add(rows, ControlsScreen.options(options()));
			return rows;
		}
	},
	KEYS("keys", Icon.KEYBOARD) {
		@Override
		List<SettingRow> rows(SettingsScreen screen) {
			List<SettingRow> rows = new ArrayList<>();
			KeyMapping[] keys = options().keyMappings.clone();
			Arrays.sort(keys);
			KeyMapping.Category category = null;
			for (KeyMapping key : keys) {
				if (key.getCategory() != category) {
					category = key.getCategory();
					rows.add(new SettingRow.Heading(category.label()));
				}
				rows.add(new SettingRow.Key(key, screen));
			}
			rows.add(new SettingRow.Heading(Component.empty()));
			rows.add(new SettingRow.Link("reset keys", Icon.RESET, SettingRow.own("options.keys.reset"), null,
				() -> Arrays.stream(keys).anyMatch(key -> !key.isDefault()), screen::resetKeys));
			return rows;
		}
	},
	CHAT("chat", Icon.CHAT) {
		@Override
		List<SettingRow> rows(SettingsScreen screen) {
			List<SettingRow> rows = new ArrayList<>();
			add(rows, ChatOptionsScreen.options(options()));
			return rows;
		}
	},
	ACCESSIBILITY("accessibility", Icon.ACCESSIBILITY) {
		@Override
		List<SettingRow> rows(SettingsScreen screen) {
			List<SettingRow> rows = new ArrayList<>();
			add(rows, AccessibilityOptionsScreen.options(options()));
			return rows;
		}
	},
	LANGUAGE("language", Icon.LANGUAGE) {
		@Override
		List<SettingRow> rows(SettingsScreen screen) {
			LanguageManager manager = Minecraft.getInstance().getLanguageManager();
			List<SettingRow> rows = new ArrayList<>();
			rows.add(new SettingRow.Link("font", Icon.OPEN, Component.translatable("options.font.title"), null,
				() -> screen.open(new FontOptionsScreen(screen, options()))));
			rows.add(new SettingRow.Heading(SettingRow.own("options.page.language")));
			List<SettingRow> others = new ArrayList<>();
			manager.getLanguages().forEach((code, language) -> {
				SettingRow row = new SettingRow.Pick("language " + code, language.toComponent(),
					() -> code.equals(manager.getSelected()), () -> screen.chooseLanguage(code));
				if (code.equals(manager.getSelected())) {
					rows.add(row);
				} else {
					others.add(row);
				}
			});
			rows.addAll(others);
			return rows;
		}
	},
	SKIN("skin", Icon.PERSON) {
		@Override
		List<SettingRow> rows(SettingsScreen screen) {
			Options options = options();
			List<SettingRow> rows = new ArrayList<>();
			for (PlayerModelPart part : PlayerModelPart.values()) {
				rows.add(new SettingRow.Switch("part " + part.getId(), part.getName(), () -> options.isModelPartEnabled(part), () -> {
					options.setModelPart(part, !options.isModelPartEnabled(part));
					options.save();
				}));
			}
			rows.add(option(options.mainHand()));
			return rows;
		}
	},
	MORE("more", Icon.MORE) {
		@Override
		List<SettingRow> rows(SettingsScreen screen) {
			Minecraft minecraft = Minecraft.getInstance();
			List<SettingRow> rows = new ArrayList<>();
			rows.add(new SettingRow.Link("vanilla", Icon.OPEN, SettingRow.own("options.vanilla"), SettingRow.own("options.vanilla.help"),
				screen::openVanilla));
			if (Neighbours.hasEssential()) {
				rows.add(new SettingRow.Link("essential", Icon.FRIENDS, SettingRow.own("options.essential"), SettingRow.own("options.essential.help"), () -> {
					if (!Neighbours.openEssentialSettings()) {
						screen.openVanilla();
					}
				}));
			}
			if (ModList.hasModMenu()) {
				rows.add(new SettingRow.Link("mod settings", Icon.MODS, SettingRow.own("mods.settings"), null, () -> {
					Screen mods = ModList.modMenu(screen);
					if (mods != null) {
						screen.open(mods);
					}
				}));
			}
			if (minecraft.level != null) {
				rows.add(new SettingRow.Link("world", Icon.WORLD, Component.translatable("options.worldOptions.button"), null,
					() -> screen.open(Game.worldOptions(screen))));
			}
			rows.add(new SettingRow.Link("online", Icon.FRIENDS, Component.translatable("options.online.title"), null,
				() -> screen.open(new OnlineOptionsScreen(screen, options()))));
			rows.add(new SettingRow.Link("telemetry", Icon.STATS, SettingRow.own("options.telemetry"),
				Component.translatable("options.telemetry.disabled"), minecraft::allowsTelemetry,
				() -> screen.open(new TelemetryInfoScreen(screen, options()))));
			rows.add(new SettingRow.Link("credits", Icon.HEART, SettingRow.own("options.credits"), null,
				() -> screen.open(new CreditsAndAttributionScreen(screen))));
			return rows;
		}
	};

	final String id;
	final Icon icon;

	SettingsPage(String id, Icon icon) {
		this.id = id;
		this.icon = icon;
	}

	abstract List<SettingRow> rows(SettingsScreen screen);

	Component label() {
		return SettingRow.own("options.page." + id);
	}

	private static Options options() {
		return Minecraft.getInstance().options;
	}

	private static String named(String kind, Enum<?> value) {
		return SettingRow.own(kind + "." + value.name().toLowerCase(java.util.Locale.ROOT)).getString();
	}

	private static String sized(ScreenshotSize size) {
		if (size == ScreenshotSize.WINDOW) {
			return named("screenshot_size", size);
		}
		Window window = Minecraft.getInstance().getWindow();
		ScreenshotSize.Pixels pixels = size.of(window.getWidth(), window.getHeight());
		String name = size == ScreenshotSize.DOUBLE ? named("screenshot_size", size) : size.label;
		return name + " (" + pixels.width() + " × " + pixels.height() + ")";
	}

	private static String percent(double value) {
		return Math.round(value * 100) + "%";
	}

	private static void add(List<SettingRow> rows, OptionInstance<?>... options) {
		for (OptionInstance<?> option : options) {
			rows.add(option(option));
		}
	}

	private static SettingRow option(OptionInstance<?> option) {
		return new SettingRow.Option<>(option, usable(option));
	}

	/** The options that need something else to be there first, by the game's own rules. */
	private static BooleanSupplier usable(OptionInstance<?> option) {
		Minecraft minecraft = Minecraft.getInstance();
		Options options = minecraft.options;
		if (option == options.maxAnisotropyBit()) {
			return () -> options.textureFiltering().get() == TextureFilteringMethod.ANISOTROPIC;
		}
		if (option == options.highContrast()) {
			return () -> minecraft.getResourcePackRepository().isAvailable("high_contrast");
		}
		if (option == options.narrator()) {
			return () -> minecraft.getNarrator().isActive();
		}
		if (option == options.rotateWithMinecart()) {
			return () -> minecraft.level != null && minecraft.level.enabledFeatures().contains(FeatureFlags.MINECART_IMPROVEMENTS);
		}
		return () -> true;
	}
}
