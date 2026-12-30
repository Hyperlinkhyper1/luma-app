package cc.lumaapp.client.widget;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.menu.Neighbours;
import cc.lumaapp.client.ui.Canvas;
import com.mojang.blaze3d.platform.Window;
import java.util.Set;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.gui.screens.multiplayer.ServerSelectionList;
import net.minecraft.client.gui.screens.worldselection.WorldSelectionList;
import org.jspecify.annotations.Nullable;

/**
 * Shows the game's own menus in a panel in the middle of the window, at the size of luma's own screens,
 * rather than large and spread over the whole window. The screen is told that the panel is all there is,
 * so it lays itself out in there. While one is open, the mouse is measured from the corner of the panel.
 */
public final class Compact {
	/** The smallest size Minecraft makes sure all its screens fit in is 320 by 240. */
	private static final int SMALL_WIDTH = 340;
	private static final int SMALL_HEIGHT = 240;
	private static final int LARGE_WIDTH = 440;
	private static final int LARGE_HEIGHT = 340;
	/** Room around the panel. With less the screen keeps the whole window. */
	private static final int MARGIN = 10;
	private static final float RADIUS = 11;
	/** Window height at which one GUI unit is one pixel, so that a button is as tall as one of luma's. */
	private static final float HEIGHT_PER_SCALE = 540;
	/** A world or server is a card of its own, with room between it and the next. */
	private static final int ROW_HEIGHT = 46;
	private static final int ROW_GAP = 2;
	private static final int CARD_PADDING = 5;
	private static final int ROW_MARGIN = 24;
	private static final String SCREENS = "net.minecraft.client.gui.screens.";

	/** A few buttons, or a message with an answer. */
	private static final Set<String> SMALL = Set.of(
		"worldselection.CreateWorldScreen", "worldselection.EditWorldScreen", "worldselection.OptimizeWorldScreen",
		"worldselection.ConfirmExperimentalFeaturesScreen",
		"DirectJoinServerScreen", "ManageServerScreen", "ConnectScreen", "DisconnectedScreen",
		"ConfirmScreen", "AlertScreen", "BackupConfirmScreen", "ConfirmLinkScreen", "NoticeWithLinkScreen",
		"DatapackLoadFailureScreen", "RecoverWorldDataScreen", "CreditsAndAttributionScreen"
	);
	/** Lists and pages of options. */
	private static final Set<String> LARGE = Set.of(
		"worldselection.SelectWorldScreen", "worldselection.WorldCreationGameRulesScreen", "worldselection.ExperimentsScreen",
		"multiplayer.JoinMultiplayerScreen", "multiplayer.SafetyScreen",
		"CreateFlatWorldScreen", "CreateBuffetWorldScreen", "PresetFlatWorldScreen",
		"packs.PackSelectionScreen", "telemetry.TelemetryInfoScreen",
		"options.OptionsScreen", "options.AccessibilityOptionsScreen", "options.ChatOptionsScreen", "options.FontOptionsScreen",
		"options.LanguageSelectScreen", "options.MouseSettingsScreen", "options.OnlineOptionsScreen",
		"options.SkinCustomizationScreen", "options.SoundOptionsScreen", "options.VideoSettingsScreen",
		"options.controls.ControlsScreen", "options.controls.KeyBindsScreen"
	);

	private record Panel(Screen screen, int x, int y, int width, int height, int scale, int windowWidth, int windowHeight) {
	}

	private static @Nullable Panel panel;
	private static boolean drawing;

	private Compact() {
	}

	/** Chooses the GUI scale for the screen that is opening, or for the game when there is none. */
	public static void opening(@Nullable Screen screen) {
		Minecraft minecraft = Minecraft.getInstance();
		int usual = minecraft.getWindow().calculateScale(minecraft.options.guiScale().get(), minecraft.isEnforceUnicode());
		int scale = scale(screen, usual);
		if (scale != minecraft.getWindow().getGuiScale()) {
			minecraft.getWindow().setGuiScale(scale);
		}
	}

	/** The scale to use where the game would use {@code usual}. Also works out where the panel goes. */
	public static int scale(@Nullable Screen screen, int usual) {
		panel = null;
		drawing = false;
		Minecraft minecraft = Minecraft.getInstance();
		if (screen == null || minecraft.level != null || !ClientConfig.get().compactMenus || !screen.getClass().getName().startsWith(SCREENS)) {
			return usual;
		}
		String name = screen.getClass().getName().substring(SCREENS.length());
		if (name.equals("options.OptionsScreen") && Neighbours.hasEssential()) {
			return usual;
		}
		boolean large = LARGE.contains(name);
		if (!large && !SMALL.contains(name)) {
			return usual;
		}
		var window = minecraft.getWindow();
		int scale = Math.min(usual, Math.max(2, Math.round(window.getHeight() / HEIGHT_PER_SCALE)));
		int fullWidth = Math.ceilDiv(window.getWidth(), scale);
		int fullHeight = Math.ceilDiv(window.getHeight(), scale);
		int width = Math.min(large ? LARGE_WIDTH : SMALL_WIDTH, fullWidth - MARGIN * 2);
		int height = Math.min(large ? LARGE_HEIGHT : SMALL_HEIGHT, fullHeight - MARGIN * 2);
		if (width < SMALL_WIDTH || height < SMALL_HEIGHT) {
			return usual;
		}
		panel = new Panel(
			screen, (fullWidth - width) / 2, (fullHeight - height) / 2, width, height, scale, window.getWidth(), window.getHeight());
		return scale;
	}

	/**
	 * Keeps a panel's GUI scale when another mod (such as Essential or FancyMenu)
	 * resets the window scale back to the player's option while the panel is open.
	 */
	public static int keepScale(Window window, int scale) {
		Panel own = panel;
		if (own == null) {
			return scale;
		}
		Minecraft minecraft = Minecraft.getInstance();
		return minecraft.level == null && minecraft.gui != null && minecraft.gui.screen() == own.screen
			&& window.getWidth() == own.windowWidth && window.getHeight() == own.windowHeight
			? own.scale : scale;
	}

	private static @Nullable Panel of(Screen screen) {
		return panel != null && panel.screen == screen ? panel : null;
	}

	public static boolean shows(Screen screen) {
		return of(screen) != null;
	}

	/** Whether the worlds and servers are cards. */
	public static boolean cards() {
		return panel != null && ClientConfig.get().widgets;
	}

	public static boolean isCard(Object row) {
		return cards() && (row instanceof WorldSelectionList.WorldListEntry
			|| row instanceof ServerSelectionList.OnlineServerEntry || row instanceof ServerSelectionList.NetworkServerEntry);
	}

	public static int rowHeight(int usual) {
		return cards() ? ROW_HEIGHT : usual;
	}

	public static int rowWidth(int usual) {
		return cards() ? panel.width - ROW_MARGIN * 2 : usual;
	}

	public static int cardGap() {
		return ROW_GAP;
	}

	/** From the edge of the row to what is on its card. */
	public static int cardInsetX() {
		return CARD_PADDING;
	}

	public static int cardInsetY() {
		return ROW_GAP + CARD_PADDING;
	}

	/** How wide the screen may be, where the window has {@code full}. */
	public static int width(Screen screen, int full) {
		Panel own = of(screen);
		return own != null ? own.width : full;
	}

	public static int height(Screen screen, int full) {
		Panel own = of(screen);
		return own != null ? own.height : full;
	}

	/** Where the mouse is measured from, in GUI units. */
	public static int left() {
		return panel != null ? panel.x : 0;
	}

	public static int top() {
		return panel != null ? panel.y : 0;
	}

	/** The part of {@link #left} that whatever is drawn now has been moved by. */
	public static int drawnLeft() {
		return drawing ? left() : 0;
	}

	public static int drawnTop() {
		return drawing ? top() : 0;
	}

	/** The background is still that of the whole window. */
	public static void beforeBackground(Screen screen, GuiGraphicsExtractor graphics) {
		if (shows(screen)) {
			screen.width = graphics.guiWidth();
			screen.height = graphics.guiHeight();
		}
	}

	/** Draws the panel, and moves everything that follows into it. */
	public static void afterBackground(Screen screen, GuiGraphicsExtractor graphics) {
		Panel own = of(screen);
		if (own == null) {
			return;
		}
		screen.width = own.width;
		screen.height = own.height;
		graphics.nextStratum();
		Canvas c = Canvas.inGui(graphics);
		c.fill(0, 0, graphics.guiWidth(), graphics.guiHeight(), 0x66100D18);
		c.rounded(own.x, own.y, own.width, own.height, RADIUS, 0xF217141F);
		c.outline(own.x, own.y, own.width, own.height, RADIUS, 0.5F, 0x26ECEAF4);
		graphics.nextStratum();
		graphics.pose().pushMatrix();
		graphics.pose().translate(own.x, own.y);
		graphics.enableScissor(0, 0, own.width, own.height);
		drawing = true;
	}

	/** Tips come last, and may stick out of the panel. */
	public static void beforeTips(GuiGraphicsExtractor graphics) {
		if (drawing) {
			graphics.disableScissor();
		}
	}

	public static void afterScreen(GuiGraphicsExtractor graphics) {
		if (drawing) {
			drawing = false;
			graphics.pose().popMatrix();
		}
	}
}
