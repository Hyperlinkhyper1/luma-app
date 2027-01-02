package cc.lumaapp.client.menu;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.data.LauncherInfo;
import cc.lumaapp.client.data.LauncherStats;
import cc.lumaapp.client.data.PlayTarget;
import cc.lumaapp.client.mc.Game;
import cc.lumaapp.client.mc.OwnTitleScreen;
import cc.lumaapp.client.media.Artwork;
import cc.lumaapp.client.media.NowPlaying;
import cc.lumaapp.client.media.Track;
import cc.lumaapp.client.scene.Ground;
import cc.lumaapp.client.scene.Look;
import cc.lumaapp.client.scene.SceneRenderer;
import cc.lumaapp.client.scene.SceneState;
import cc.lumaapp.client.scene.Shop;
import cc.lumaapp.client.studio.Capturer;
import cc.lumaapp.client.studio.Studio;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import cc.lumaapp.client.wardrobe.Slot;
import com.mojang.blaze3d.platform.InputConstants;
import com.mojang.realmsclient.RealmsMainScreen;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CompletableFuture;
import java.util.function.Supplier;
import net.fabricmc.loader.api.FabricLoader;
import net.minecraft.SharedConstants;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.screens.CreditsAndAttributionScreen;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.gui.screens.TitleScreen;
import net.minecraft.client.gui.screens.multiplayer.JoinMultiplayerScreen;
import net.minecraft.client.gui.screens.multiplayer.SafetyScreen;
import net.minecraft.client.gui.screens.options.AccessibilityOptionsScreen;
import net.minecraft.client.gui.screens.options.LanguageSelectScreen;
import net.minecraft.client.gui.screens.options.OnlineOptionsScreen;
import net.minecraft.client.gui.screens.packs.PackSelectionScreen;
import net.minecraft.client.gui.screens.worldselection.CreateWorldScreen;
import net.minecraft.client.gui.screens.worldselection.SelectWorldScreen;
import net.minecraft.client.input.KeyEvent;
import net.minecraft.client.input.MouseButtonEvent;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.network.chat.Component;
import net.minecraft.sounds.SoundSource;
import net.minecraft.util.Util;
import net.minecraft.world.entity.HumanoidArm;
import net.minecraft.world.entity.player.PlayerModelPart;
import net.minecraft.world.entity.player.PlayerSkin;
import org.joml.Vector3f;
import org.jspecify.annotations.Nullable;

/**
 * luma's main menu. It is a TitleScreen as far as the game and other mods can
 * tell, but draws nothing of the original.
 */
public final class LumaTitleScreen extends OwnTitleScreen {
	private enum Tab {
		PLAY("play", Icon.PLAY),
		WARDROBE("wardrobe", Icon.WARDROBE),
		MODS("mods", Icon.MODS),
		STATS("stats", Icon.STATS);

		final String id;
		final Icon icon;

		Tab(String id, Icon icon) {
			this.id = id;
			this.icon = icon;
		}
	}

	private static final float EDGE = 34;
	private static final float LEFT_WIDTH = 430;
	private static final float CARD_WIDTH = 394;
	private static final float SIDE_PANEL = 520;

	private final Ui ui = new Ui();
	private final PlayTargets targets = new PlayTargets();
	private final Supplier<PlayerSkin> skin;
	private final long openedAt = Util.getMillis();
	private ModList mods = new ModList();
	private @Nullable CompletableFuture<LauncherStats> stats;
	private @Nullable CompletableFuture<LauncherStats> launcherStats;
	private final StatsPanel statsPanel = new StatsPanel(ui);
	private boolean allInstances;
	private Tab tab = Tab.PLAY;
	private int selected;
	private float turned;
	/** Where the player turns to by themself, to show what was just put on. */
	private @Nullable Float turnTo;
	private final ClothesPanel clothes = new ClothesPanel(ui, this::turnFor);
	private boolean skinParts;
	private boolean turning;
	private float scroll;
	private float scrollRoom;
	/** Where the bar at the top ends. */
	private static final float TOP = 76;
	/** Where panels were drawn last, which are in front of the houses. */
	private final List<float[]> panels = new ArrayList<>();
	/** The shop the player is on their way to. */
	private @Nullable Shop going;

	public LumaTitleScreen() {
		super(false);
		skin = minecraft.getSkinManager().createLookup(minecraft.getGameProfile(), false);
	}

	private static String t(String key, Object... values) {
		return I18n.get("luma_client." + key, values);
	}

	@Override
	protected void init() {
	}

	@Override
	public void added() {
		Capturer.stop();
		Studio.closed();
		targets.load();
		stats = LauncherStats.loadInstance();
		LauncherInfo.Everything launcher = LauncherInfo.get().launcher;
		launcherStats = launcher == null ? null : LauncherStats.load(launcher);
		selected = 0;
	}

	@Override
	public void removed() {
		targets.close();
		mods.close();
		clothes.close();
	}

	@Override
	public void tick() {
		Shop entered = Backdrop.stroll().arrived();
		if (entered != null) {
			open(new ShopScreen(this, entered));
			return;
		}
		targets.tick(tab == Tab.PLAY && multiplayer());
	}

	private boolean multiplayer() {
		return ClientConfig.get().multiplayerTab;
	}

	private void open(Screen screen) {
		minecraft.gui.setScreen(screen);
	}

	@Override
	protected void draw(GuiGraphicsExtractor graphics) {
		Canvas c = new Canvas(graphics);
		ui.begin(c);
		if (turnTo != null) {
			turned += (turnTo - turned) * (1 - (float) Math.exp(-ui.seconds() * 7));
		}
		SceneState scene = Backdrop.draw(
			c, width, height, tab == Tab.WARDROBE ? 1 : 0, tab == Tab.PLAY ? 0 : 1, turned);
		if (Backdrop.stroll().goes()) {
			onTheWay(c, scene);
			return;
		}
		if (scene != null) {
			houses(c, scene);
			nameTag(c, scene);
		}
		panels.clear();
		topBar(c);
		switch (tab) {
			case PLAY -> play(c);
			case WARDROBE -> wardrobe(c);
			case MODS -> mods(c);
			case STATS -> stats(c);
		}
		footer(c);
		ui.end();
		float opening = 1 - (Util.getMillis() - openedAt) / 500.0F;
		dark(c, Math.max(opening, Backdrop.stroll().veil()));
	}

	private static void dark(Canvas c, float strength) {
		if (strength > 0) {
			c.fill(0, 0, c.width + 1, c.height + 1, Palette.fade(0xFF0C0919, strength));
		}
	}

	/** Only the village, while the player walks to a shop. It is built in the meantime. */
	private void onTheWay(Canvas c, @Nullable SceneState scene) {
		if (going != null) {
			SceneRenderer.INSTANCE.ready(going);
		}
		if (scene != null) {
			nameTag(c, scene);
		}
		String hint = t("shop.hurry");
		c.centered(Face.REGULAR, 15, hint, c.width / 2, c.height - 40, Palette.fade(Palette.TEXT_SECONDARY, Backdrop.stroll().away()));
		ui.end();
		dark(c, Backdrop.stroll().veil());
	}

	/** The houses are shops: each has its sign over the door, and a click sends the player in. */
	private void houses(Canvas c, SceneState scene) {
		float show = ui.ease("signs", tab == Tab.PLAY ? 1 : 0, 10);
		boolean covered = tab != Tab.PLAY || panels.stream().anyMatch(at -> ui.hovering(at[0], at[1], at[2], at[3]));
		float aspect = c.width / c.height;
		Shop pointed = null;
		for (Shop shop : Shop.values()) {
			float[] sign = at(scene, shop.sign(), aspect);
			if (sign == null || show < 0.02F) {
				continue;
			}
			float left = c.width;
			float right = 0;
			float top = c.height;
			float bottom = 0;
			for (Vector3f corner : shop.corners()) {
				float[] point = at(scene, corner, aspect);
				if (point != null) {
					left = Math.min(left, point[0] * c.width);
					right = Math.max(right, point[0] * c.width);
					top = Math.min(top, point[1] * c.height);
					bottom = Math.max(bottom, point[1] * c.height);
				}
			}
			left = Math.max(0, left);
			right = Math.min(c.width, right);
			top = Math.max(TOP, top);
			bottom = Math.min(c.height, bottom);
			if (right - left < 60 || bottom - top < 60) {
				continue;
			}
			float hover = ui.ease("sign " + shop.id, 0, 18);
			if (!covered) {
				hover = ui.area("house " + shop.id, shop.title, left, top, right - left, bottom - top, () -> enter(shop));
				if (hover > 0.5F) {
					pointed = shop;
				}
			}
			sign(c, shop, sign[0] * c.width, Math.max(TOP + 30, sign[1] * c.height), hover, show);
		}
		Backdrop.stroll().point(pointed);
	}

	private static float @Nullable [] at(SceneState scene, Vector3f point, float aspect) {
		return SceneRenderer.project(scene, point.x, point.y, point.z, aspect);
	}

	/** A round sign that opens up to the name of the shop and what it sells. */
	private static void sign(Canvas c, Shop shop, float x, float y, float open, float show) {
		String sells = t("shop.sells." + shop.id);
		float words = Math.max(c.textWidth(Face.BOLD, 18, shop.title), c.textWidth(Face.REGULAR, 14, sells)) + 14;
		float h = 36 + 14 * open;
		float w = h + words * open;
		float left = Math.clamp(x - w / 2, 12, Math.max(12, c.width - w - 12));
		c.alpha(show * (0.82F + 0.18F * open));
		c.rounded(left, y - h / 2, w, h, h / 2, 0xE617141F);
		c.outline(left, y - h / 2, w, h, h / 2, 1.5F, Palette.mix(0x66B49DF5, Palette.ACCENT, open));
		c.icon(Icon.WARDROBE, left + h / 2, y, 20 + 4 * open, Palette.ACCENT);
		if (open > 0.6F) {
			c.alpha(show * (open - 0.6F) / 0.4F);
			c.text(Face.BOLD, 18, shop.title, left + h - 4, y - 9, Palette.TEXT);
			c.text(Face.REGULAR, 14, sells, left + h - 4, y + 12, Palette.TEXT_SECONDARY);
		}
		c.alpha(1);
	}

	private void enter(Shop shop) {
		Ground ground = SceneRenderer.INSTANCE.ground(Look.now());
		if (ground != null) {
			going = shop;
			turned = 0;
			turnTo = null;
			Backdrop.stroll().goTo(shop, ground);
		}
	}

	private void nameTag(Canvas c, SceneState scene) {
		float show = ui.ease("name tag", tab == Tab.PLAY ? 1 : 0, 10);
		Vector3f feet = Backdrop.feet();
		float[] at = SceneRenderer.project(scene, feet.x, feet.y + 2.25F, feet.z, c.width / c.height);
		if (at == null || show < 0.02F) {
			return;
		}
		c.alpha(show);
		String name = minecraft.getUser().getName();
		String you = t("you");
		float nameWidth = c.textWidth(Face.MEDIUM, 17, name);
		float w = nameWidth + c.textWidth(Face.REGULAR, 15, you) + 32;
		float x = at[0] * c.width - w / 2;
		float y = at[1] * c.height - 34;
		c.rounded(x, y, w, 34, 9, 0xCC17141F);
		c.outline(x, y, w, 34, 9, 1.5F, Palette.ACCENT);
		c.text(Face.MEDIUM, 17, name, x + 12, y + 17, Palette.TEXT);
		c.text(Face.REGULAR, 15, you, x + 20 + nameWidth, y + 17, Palette.TEXT_SECONDARY);
		c.alpha(1);
	}

	private void topBar(Canvas c) {
		float middle = 38;
		c.image(LumaClient.id("icon.png"), EDGE, middle - 19, 38, 38, 0, 0, 1, 1, true);
		c.text(Face.BOLD, 27, "luma", EDGE + 50, middle, Palette.TEXT);

		float gap = 36;
		float total = -gap;
		for (Tab each : Tab.values()) {
			total += c.textWidth(Face.MEDIUM, 18, t("tab." + each.id)) + gap;
		}
		float x = c.width / 2 - total / 2;
		for (Tab each : Tab.values()) {
			String label = t("tab." + each.id);
			float w = c.textWidth(Face.MEDIUM, 18, label);
			float hover = ui.area("tab " + each.id, label, x - gap / 2, middle - 24, w + gap, 48, () -> show(each));
			float on = ui.ease("tab on " + each.id, tab == each ? 1 : 0, 14);
			c.text(Face.MEDIUM, 18, label, x, middle, Palette.mix(Palette.TEXT_SECONDARY, Palette.TEXT, Math.max(on, hover)));
			c.rounded(x + w / 2 - w / 2 * on, middle + 19, w * on, 3, 1.5F, Palette.fade(Palette.ACCENT, on));
			x += w + gap;
		}

		x = c.width - EDGE - 12;
		ui.iconButton("quit", Icon.CLOSE, I18n.get("menu.quit"), x, middle,
			() -> minecraft.getReportingContext().draftReportHandled(minecraft, this, minecraft::stop, true));
		x -= 46;
		boolean full = minecraft.options.fullscreen().get();
		ui.iconButton("fullscreen", full ? Icon.FULLSCREEN_EXIT : Icon.FULLSCREEN, I18n.get("options.fullscreen"), x, middle, () -> {
			minecraft.options.fullscreen().set(!full);
			minecraft.options.save();
		});
		x -= 64;
		c.face(skin.get().body().texturePath(), x, middle - 18, 36);
		if (c.width > 1560) {
			String name = c.fit(Face.MEDIUM, 17, minecraft.getUser().getName(), 150);
			c.right(Face.MEDIUM, 17, name, x - 12, middle, Palette.TEXT);
			x -= c.textWidth(Face.MEDIUM, 17, name) + 12;
		}
		x -= 40;
		ui.iconButton("options", Icon.SETTINGS, I18n.get("menu.options").replace("...", ""), x, middle,
			() -> openSettings(SettingsPage.VIDEO, () -> Game.options(this)));
		x -= 46;
		ui.iconButton("client", Icon.TUNE, t("settings.title"), x, middle, () -> open(new ClientSettingsScreen(this)));
		x -= 46;
		ui.iconButton("packs", Icon.PALETTE, I18n.get("resourcePack.title"), x, middle, this::openPacks);
		x -= 46;
		if (minecraft.allowsMultiplayer()) {
			ui.iconButton("realms", Icon.CLOUD, I18n.get("menu.online"), x, middle, () -> open(new RealmsMainScreen(this)));
			x -= 46;
		}
		ui.iconButton("game menu", Icon.HOME, t("game_menu"), x, middle, () -> open(new GameMenu()));
		x -= 46;
		if (minecraft.friendsEnabled()) {
			ui.iconButton("friends", Icon.FRIENDS, t("friends"), x, middle, () -> OnlineOptionsScreen.confirmFriendsListEnabled(
				minecraft, () -> open(Game.friends(this)), this));
		}
	}

	private void show(Tab next) {
		tab = next;
		scroll = 0;
		statsPanel.top();
		if (next != Tab.WARDROBE) {
			turned = 0;
			turnTo = null;
		}
	}

	/** luma's settings, or the game's own screen for a player who prefers that. */
	private void openSettings(SettingsPage page, Supplier<Screen> vanilla) {
		open(ClientConfig.get().ownSettings ? new SettingsScreen(this, page) : vanilla.get());
	}

	private void openPacks() {
		if (ClientConfig.get().ownSettings) {
			open(new PacksScreen(this));
			return;
		}
		open(new PackSelectionScreen(minecraft.getResourcePackRepository(), packs -> {
			minecraft.options.updateResourcePacks(packs);
			open(this);
		}, minecraft.getResourcePackDirectory(), Component.translatable("resourcePack.title")));
	}

	private void play(Canvas c) {
		float bottom = c.height - 44;
		leftColumn(c, bottom);
		playCard(c, c.width - EDGE - CARD_WIDTH, bottom);
	}

	private void leftColumn(Canvas c, float bottom) {
		float y = bottom - 62;
		float quick = 236;
		c.panel(EDGE, y, LEFT_WIDTH - quick - 14, 62, 16);
		c.face(skin.get().body().texturePath(), EDGE + 14, y + 13, 36);
		c.text(Face.MEDIUM, 17, c.fit(Face.MEDIUM, 17, minecraft.getUser().getName(), LEFT_WIDTH - quick - 90), EDGE + 62, y + 22, Palette.TEXT);
		c.text(Face.REGULAR, 14, t("ready"), EDGE + 62, y + 42, Palette.SUCCESS);

		float x = EDGE + LEFT_WIDTH - quick;
		c.panel(x, y, quick, 62, 16);
		float step = quick / 5;
		ui.iconButton("language", Icon.LANGUAGE, I18n.get("options.language.title"), x + step * 0.5F, y + 31, 44, 23, false,
			() -> openSettings(SettingsPage.LANGUAGE, () -> new LanguageSelectScreen(this, minecraft.options, minecraft.getLanguageManager())));
		ui.iconButton("accessibility", Icon.ACCESSIBILITY, I18n.get("options.accessibility.title"), x + step * 1.5F, y + 31, 44, 23, false,
			() -> openSettings(SettingsPage.ACCESSIBILITY, () -> new AccessibilityOptionsScreen(this, minecraft.options)));
		ui.iconButton("screenshots", Icon.PHOTOS, t("screenshots"), x + step * 2.5F, y + 31, 44, 23, false,
			() -> open(new ScreenshotsScreen(this)));
		ui.iconButton("captures", Icon.WORLD, t("studio.captures"), x + step * 3.5F, y + 31, 44, 23, false,
			() -> open(new CapturesScreen(this)));
		var music = minecraft.options.getSoundSourceOptionInstance(SoundSource.MUSIC);
		boolean on = music.get() > 0;
		ui.iconButton("music", on ? Icon.VOLUME : Icon.MUTED, t(on ? "music.mute" : "music.unmute"), x + step * 4.5F, y + 31, 44, 23, false, () -> {
			music.set(on ? 0.0 : 1.0);
			minecraft.options.save();
		});

		y -= 12 + 62;
		instance(c, y);
		if (GameMenu.hasEssential()) {
			y -= 12 + 62;
			essential(c, y);
		}
		Track track = NowPlaying.track();
		if (track != null) {
			y -= 12 + 146;
			nowPlaying(c, track, y);
		}
		panels.add(new float[] {EDGE, y, LEFT_WIDTH, c.height - y});
	}

	private void essential(Canvas c, float y) {
		float hover = ui.area("essential", "Essential", EDGE, y, LEFT_WIDTH, 62, () -> open(new GameMenu()));
		c.panel(EDGE, y, LEFT_WIDTH, 62, 16);
		c.rounded(EDGE, y, LEFT_WIDTH, 62, 16, Palette.fade(0x18FFFFFF, hover));
		c.icon(Icon.FRIENDS, EDGE + 32, y + 31, 24, Palette.ACCENT);
		c.text(Face.MEDIUM, 17, "Essential", EDGE + 62, y + 22, Palette.TEXT);
		c.text(Face.REGULAR, 14, c.fit(Face.REGULAR, 14, t("game_menu.essential"), LEFT_WIDTH - 110), EDGE + 62, y + 42, Palette.TEXT_SECONDARY);
		c.icon(Icon.CHEVRON, EDGE + LEFT_WIDTH - 28, y + 31, 22, Palette.mix(Palette.TEXT_MUTED, Palette.TEXT, hover));
	}

	private void instance(Canvas c, float y) {
		String name = LauncherInfo.get().instanceName.isBlank() ? "Minecraft " + version() : LauncherInfo.get().instanceName;
		float hover = ui.area("instance", name, EDGE, y, LEFT_WIDTH, 62, () -> show(Tab.MODS));
		c.panel(EDGE, y, LEFT_WIDTH, 62, 16);
		c.rounded(EDGE, y, LEFT_WIDTH, 62, 16, Palette.fade(0x18FFFFFF, hover));
		c.icon(Icon.ROCKET, EDGE + 32, y + 31, 24, Palette.ACCENT);
		c.text(Face.MEDIUM, 17, c.fit(Face.MEDIUM, 17, name, LEFT_WIDTH - 120), EDGE + 62, y + 22, Palette.TEXT);
		String detail = t(mods.entries.size() == 1 ? "mods.one" : "mods.count", mods.entries.size());
		long played = LauncherInfo.get().playTimeSeconds;
		if (played >= 60) {
			detail += " · " + t("played", duration(played));
		}
		c.text(Face.REGULAR, 14, detail, EDGE + 62, y + 42, Palette.TEXT_SECONDARY);
		c.icon(Icon.CHEVRON, EDGE + LEFT_WIDTH - 28, y + 31, 22, Palette.mix(Palette.TEXT_MUTED, Palette.TEXT, hover));
	}

	private void nowPlaying(Canvas c, Track track, float y) {
		var cover = Artwork.CURRENT.of(track);
		int color = Artwork.CURRENT.color();
		c.panel(EDGE, y, LEFT_WIDTH, 146, 18);
		c.rounded(EDGE, y, LEFT_WIDTH, 146, 18, Palette.fade(color, 0.26F), Palette.fade(color, 0.05F));
		if (cover != null) {
			c.image(cover, EDGE + 16, y + 16, 72, 72);
		} else {
			c.rounded(EDGE + 16, y + 16, 72, 72, 12, 0x26FFFFFF);
			c.icon(Icon.MUSIC, EDGE + 52, y + 52, 32, Palette.TEXT_SECONDARY);
		}
		float room = LEFT_WIDTH - 104 - 76;
		c.text(Face.MEDIUM, 18, c.fit(Face.MEDIUM, 18, track.title(), room), EDGE + 104, y + 38, Palette.TEXT);
		c.text(Face.REGULAR, 15, c.fit(Face.REGULAR, 15, track.by(), room), EDGE + 104, y + 64, Palette.TEXT_SECONDARY);

		float buttonX = EDGE + LEFT_WIDTH - 40;
		float hover = ui.area("song toggle", t(track.playing() ? "song.pause" : "song.play"), buttonX - 23, y + 29, 46, 46, NowPlaying::toggle);
		c.rounded(buttonX - 23, y + 29, 46, 46, 23, Palette.mix(color, 0xFFFFFFFF, hover * 0.25F));
		c.icon(track.playing() ? Icon.PAUSE : Icon.PLAY, buttonX, y + 52, 28, 0xFF17141F);

		float barY = y + 116;
		skip(c, "song back", Icon.PREVIOUS, t("song.previous"), EDGE + 30, barY, track.canSkipBack(), NowPlaying::previous);
		skip(c, "song next", Icon.NEXT, t("song.next"), EDGE + LEFT_WIDTH - 30, barY, track.canSkipAhead(), NowPlaying::next);
		if (track.durationMs() > 0) {
			long now = track.positionNow();
			c.right(Face.REGULAR, 14, Track.clock(now), EDGE + 92, barY, Palette.TEXT_SECONDARY);
			c.text(Face.REGULAR, 14, Track.clock(track.durationMs()), EDGE + LEFT_WIDTH - 92, barY, Palette.TEXT_SECONDARY);
			float left = EDGE + 102;
			float length = LEFT_WIDTH - 204;
			c.rounded(left, barY - 2.5F, length, 5, 2.5F, 0x33FFFFFF);
			c.rounded(left, barY - 2.5F, Math.max(5, length * now / track.durationMs()), 5, 2.5F, color);
		}
	}

	private void skip(Canvas c, String id, Icon icon, String label, float x, float y, boolean can, Runnable action) {
		float hover = can ? ui.area(id, label, x - 18, y - 18, 36, 36, action) : 0;
		c.icon(icon, x, y, 24, can ? Palette.mix(Palette.TEXT_SECONDARY, Palette.TEXT, hover) : 0x4DB6B0C9);
	}

	static String duration(long seconds) {
		return seconds >= 3600
			? t("time.hours", seconds / 3600, seconds / 60 % 60)
			: t("time.minutes", seconds / 60);
	}

	private void playCard(Canvas c, float x, float bottom) {
		float h = 386;
		float y = bottom - h;
		c.panel(x, y, CARD_WIDTH, h, 20);
		panels.add(new float[] {x, y, CARD_WIDTH, h});
		float inner = CARD_WIDTH - 28;
		boolean online = multiplayer();
		float slide = slider(c, "play tab", x + 14, y + 14, inner, online);
		segment(c, "singleplayer", I18n.get("menu.singleplayer"), x + 14, y + 14, inner / 2, 1 - slide, () -> showOnline(false));
		segment(c, "multiplayer", I18n.get("menu.multiplayer"), x + 14 + inner / 2, y + 14, inner / 2, slide, () -> showOnline(true));

		String blocked = online ? multiplayerBlocked() : null;
		List<PlayTarget> list = targets.shown(online);
		selected = Math.clamp(selected, 0, Math.max(0, list.size() - 1));
		PlayTarget target = blocked != null || list.isEmpty() ? null : list.get(selected);
		float middle = y + 128;
		if (target != null) {
			c.roundedImage(target.icon(), x + 14, y + 74, 108, 108, 14);
			c.outline(x + 14, y + 74, 108, 108, 14, 1.5F, 0x33ECEAF4);
			float room = CARD_WIDTH - 154;
			c.text(Face.MEDIUM, 25, c.fit(Face.MEDIUM, 25, target.name(), room), x + 138, middle - 17, Palette.TEXT);
			float textX = x + 138;
			if (target.dot() != 0) {
				c.rounded(textX, middle + 12, 9, 9, 4.5F, target.dot());
				textX += 17;
			}
			c.text(Face.REGULAR, 16, c.fit(Face.REGULAR, 16, target.detail(), x + CARD_WIDTH - 16 - textX), textX, middle + 17, Palette.TEXT_SECONDARY);
		} else {
			c.icon(online ? Icon.SERVER : Icon.WORLD, x + CARD_WIDTH / 2, middle - 20, 44, Palette.TEXT_MUTED);
			String message = blocked != null ? blocked
				: targets.loading(online) ? t("play.loading") : t(online ? "play.no_servers" : "play.no_worlds");
			c.centered(Face.REGULAR, 16, c.fit(Face.REGULAR, 16, message, inner), x + CARD_WIDTH / 2, middle + 28, Palette.TEXT_SECONDARY);
		}

		float buttonY = y + 208;
		boolean usable = blocked == null && !targets.loading(online);
		String label = target != null ? t("play") : t(online ? "play.add_server" : "play.create_world");
		float hover = usable ? ui.area("play", label, x + 14, buttonY, inner, 72, () -> start(target, online)) : 0;
		c.rounded(x + 14, buttonY, inner, 72, 15, usable ? Palette.mix(Palette.ACCENT, Palette.ACCENT_HOVER, hover) : 0xFF3A3450);
		c.centered(Face.BOLD, 26, c.fit(Face.BOLD, 26, label, inner - 24), x + CARD_WIDTH / 2, buttonY + 36, usable ? Palette.ON_ACCENT : Palette.TEXT_MUTED);

		c.fill(x + 1, y + h - 78, CARD_WIDTH - 2, 1, 0x26ECEAF4);
		float rowY = y + h - 39;
		String recent = t("play.recent");
		c.text(Face.REGULAR, 15, recent, x + 16, rowY, Palette.TEXT_SECONDARY);
		float iconX = x + 28 + c.textWidth(Face.REGULAR, 15, recent);
		String all = t("play.all", targets.count(online));
		float allWidth = c.textWidth(Face.MEDIUM, 16, all) + 54;
		if (blocked == null) {
			for (int i = 0; i < list.size() && iconX + 44 < x + CARD_WIDTH - allWidth - 20; i++) {
				int index = i;
				PlayTarget each = list.get(i);
				float over = ui.area("recent " + online + i, each.name(), iconX, rowY - 21, 42, 42, () -> selected = index);
				c.image(each.icon(), iconX + 4, rowY - 17, 34, 34);
				c.outline(iconX, rowY - 21, 42, 42, 10, 2, i == selected ? Palette.ACCENT : Palette.mix(0x00B49DF5, 0x99B49DF5, over));
				iconX += 48;
			}
			float allX = x + CARD_WIDTH - 14 - allWidth;
			float over = ui.area("all", all, allX, rowY - 21, allWidth, 42, () -> openAll(online));
			c.rounded(allX, rowY - 21, allWidth, 42, 11, Palette.mix(0x1FFFFFFF, 0x38FFFFFF, over));
			c.text(Face.MEDIUM, 16, all, allX + 14, rowY, Palette.TEXT);
			c.icon(Icon.ARROW, allX + allWidth - 22, rowY, 20, Palette.TEXT);
		}
	}

	private void showOnline(boolean online) {
		ClientConfig.get().multiplayerTab = online;
		ClientConfig.save();
		selected = 0;
	}

	/** What is behind two segments. Returns how far it is towards the second, 0 to 1. */
	private float slider(Canvas c, String id, float x, float y, float w, boolean second) {
		c.rounded(x, y, w, 40, 11, 0x66100D18);
		float slide = ui.ease(id, second ? 1 : 0, 14);
		c.rounded(x + 3 + slide * (w / 2 - 3), y + 3, w / 2 - 3, 34, 9, Palette.ACCENT);
		return slide;
	}

	private void segment(Canvas c, String id, String label, float x, float y, float w, float on, Runnable action) {
		float hover = ui.area(id, label, x, y, w, 40, action);
		int idle = Palette.mix(Palette.TEXT_SECONDARY, Palette.TEXT, hover);
		c.centered(Face.MEDIUM, 17, c.fit(Face.MEDIUM, 17, label, w - 16), x + w / 2, y + 20, Palette.mix(idle, Palette.ON_ACCENT, on));
	}

	private @Nullable String multiplayerBlocked() {
		if (minecraft.allowsMultiplayer()) {
			return null;
		}
		if (minecraft.isNameBanned()) {
			return I18n.get("title.multiplayer.disabled.banned.name");
		}
		var ban = minecraft.multiplayerBan();
		if (ban == null) {
			return I18n.get("title.multiplayer.disabled");
		}
		return I18n.get(ban.expires() != null
			? "title.multiplayer.disabled.banned.temporary" : "title.multiplayer.disabled.banned.permanent");
	}

	private void start(@Nullable PlayTarget target, boolean online) {
		if (target != null) {
			target.play(this);
		} else if (online) {
			openAll(true);
		} else {
			CreateWorldScreen.openFresh(minecraft, () -> open(this));
		}
	}

	private void openAll(boolean online) {
		if (!online) {
			open(new SelectWorldScreen(this));
		} else {
			open(minecraft.options.skipMultiplayerWarning ? new JoinMultiplayerScreen(this) : new SafetyScreen(this));
		}
	}

	/** The panel the other tabs use, beside the player. Returns its left, top, width and height. */
	private float[] sidePanel(Canvas c, String title, String subtitle, float width) {
		float h = Math.min(860, c.height - 170);
		float x = c.width - EDGE - width;
		float y = 96;
		c.panel(x, y, width, h, 20);
		c.text(Face.BOLD, 26, title, x + 28, y + 40, Palette.TEXT);
		c.text(Face.REGULAR, 16, c.fit(Face.REGULAR, 16, subtitle, width - 56), x + 28, y + 70, Palette.TEXT_SECONDARY);
		return new float[] {x, y, width, h};
	}

	private void wardrobe(Canvas c) {
		float[] p = sidePanel(c, t("tab.wardrobe"), t("wardrobe.subtitle"), SIDE_PANEL);
		float x = p[0] + 24;
		float y = p[1] + 98;
		float w = p[2] - 48;
		float slide = slider(c, "wardrobe tab", x, y, w, skinParts);
		segment(c, "wardrobe clothes", t("wardrobe.clothes"), x, y, w / 2, 1 - slide, () -> skinParts = false);
		segment(c, "wardrobe skin", t("wardrobe.skin"), x + w / 2, y, w / 2, slide, () -> skinParts = true);
		y += 56;
		if (!skinParts) {
			clothes.draw(c, x, y, w, p[1] + p[3] - 20 - y);
			return;
		}
		float step = Math.min(58, (p[1] + p[3] - 20 - y) / 8);
		for (PlayerModelPart part : PlayerModelPart.values()) {
			boolean on = minecraft.options.isModelPartEnabled(part);
			ui.toggle("part " + part.getId(), part == PlayerModelPart.HAT ? Icon.HEART : Icon.WARDROBE, part.getName().getString(), x, y, w, on, () -> {
				minecraft.options.setModelPart(part, !on);
				minecraft.options.save();
			});
			y += step;
		}
		boolean left = minecraft.options.mainHand().get() == HumanoidArm.LEFT;
		ui.toggle("main hand", Icon.ACCESSIBILITY, t("wardrobe.left_handed"), x, y, w, left, () -> {
			minecraft.options.mainHand().set(left ? HumanoidArm.RIGHT : HumanoidArm.LEFT);
			minecraft.options.save();
		});
	}

	/** Turns the player round to the side a place is on, the short way. */
	private void turnFor(Slot slot) {
		float goal = slot.behind() ? 155 : 0;
		turnTo = goal + 360 * Math.round((turned - goal) / 360);
	}

	private void mods(Canvas c) {
		int count = mods.entries.size();
		float[] p = sidePanel(c, t("tab.mods"), t(count == 1 ? "mods.one" : "mods.count", count), SIDE_PANEL + 60);
		float x = p[0] + 20;
		float w = p[2] - 40;
		float top = p[1] + 96;
		float room = p[3] - 96 - 84;
		float row = 74;
		scrollRoom = Math.max(0, count * row - room);
		scroll = Math.clamp(scroll, 0, scrollRoom);
		float at = ui.ease("mods scroll", scroll, 20);
		c.clip(x, top, w, room, () -> {
			for (int i = 0; i < count; i++) {
				float y = top + i * row - at;
				if (y + row < top || y > top + room) {
					continue;
				}
				ModList.Entry mod = mods.entries.get(i);
				c.rounded(x, y, w, row - 8, 13, ui.hovering(x, Math.max(top, y), w, Math.min(row - 8, top + room - y)) ? 0x24FFFFFF : 0x12FFFFFF);
				var icon = mod.icon();
				if (icon != null) {
					c.image(icon, x + 11, y + 11, 44, 44, 0, 0, 1, 1, true);
				} else {
					c.rounded(x + 11, y + 11, 44, 44, 10, Palette.ACCENT_SUBTLE);
					c.icon(Icon.MODS, x + 33, y + 33, 24, Palette.ACCENT);
				}
				String version = c.fit(Face.REGULAR, 14, mod.version, 170);
				float versionWidth = c.textWidth(Face.REGULAR, 14, version);
				c.text(Face.MEDIUM, 17, c.fit(Face.MEDIUM, 17, mod.name, w - 96 - versionWidth), x + 68, y + 23, Palette.TEXT);
				c.text(Face.REGULAR, 14, version, x + w - 14 - versionWidth, y + 23, Palette.TEXT_MUTED);
				c.text(Face.REGULAR, 14, c.fit(Face.REGULAR, 14, mod.description, w - 84), x + 68, y + 45, Palette.TEXT_SECONDARY);
			}
		});
		if (scrollRoom > 0) {
			float thumb = Math.max(40, room * room / (count * row));
			c.rounded(p[0] + p[2] - 11, top + (room - thumb) * at / scrollRoom, 5, thumb, 2.5F, 0x40FFFFFF);
		}
		float y = p[1] + p[3] - 66;
		boolean menu = ModList.hasModMenu();
		float half = menu ? (w - 12) / 2 : w;
		ui.button("mods folder", t("mods.folder"), x, y, half, 46, false, () -> {
			java.nio.file.Path folder = FabricLoader.getInstance().getGameDir().resolve("mods");
			if (folder.toFile().isDirectory() || folder.toFile().mkdirs()) {
				Game.openFolder(folder);
			}
		});
		if (menu) {
			ui.button("mod menu", t("mods.settings"), x + half + 12, y, half, 46, true, () -> {
				Screen screen = ModList.modMenu(this);
				if (screen != null) {
					open(screen);
				}
			});
		}
	}

	private void stats(Canvas c) {
		LauncherInfo info = LauncherInfo.get();
		LauncherInfo.Everything launcher = info.launcher;
		boolean everything = allInstances && launcher != null;
		String subtitle = everything
			? t(launcher.instances == 1 ? "stats.instances.one" : "stats.instances", number(launcher.instances))
			: info.instanceName.isBlank() ? "Minecraft " + version() : info.instanceName;
		float[] p = sidePanel(c, t("tab.stats"), subtitle, SIDE_PANEL + 60);
		ui.button("stats more", t("stats.more"), p[0] + p[2] - 24 - 190, p[1] + 20, 190, 38, false,
			() -> open(new StatsScreen(this, stats, launcherStats, everything)));
		float x = p[0] + 24;
		float y = p[1] + 98;
		float w = p[2] - 48;
		if (launcher != null) {
			float slide = slider(c, "stats tab", x, y, w, everything);
			segment(c, "stats instance", t("stats.this_instance"), x, y, w / 2, 1 - slide, () -> showStats(false));
			segment(c, "stats all", t("stats.all_instances"), x + w / 2, y, w / 2, slide, () -> showStats(true));
			y += 56;
		}
		long session = (System.currentTimeMillis() - LumaClient.STARTED_AT) / 1000;
		long played = (everything ? launcher.playTimeSeconds : info.playTimeSeconds) + session;
		long launches = Math.max(1, everything ? launcher.launches : info.launches);
		statsPanel.draw(c, x, y, w, p[1] + p[3] - 20 - y, played, launches, everything ? launcherStats : stats, everything);
	}

	private void showStats(boolean all) {
		allInstances = all;
		statsPanel.top();
	}

	static String number(long value) {
		return java.text.NumberFormat.getIntegerInstance().format(value);
	}

	static String distance(long centimetres) {
		return centimetres < 100_000
			? number(centimetres / 100) + " m"
			: String.format("%.1f km", centimetres / 100_000.0);
	}

	private static String version() {
		return SharedConstants.getCurrentVersion().name();
	}

	private void footer(Canvas c) {
		float y = c.height - 20;
		String left = "Luma Client " + LumaClient.version() + "   Minecraft " + version() + "   Fabric " + FabricLoader.getInstance()
			.getModContainer("fabricloader").map(mod -> mod.getMetadata().getVersion().getFriendlyString()).orElse("");
		c.text(Face.REGULAR, 14, left, EDGE + 4, y, Palette.TEXT_MUTED);
		String credits = I18n.get("title.credits");
		float w = c.textWidth(Face.REGULAR, 14, credits);
		float hover = ui.area("credits", credits, c.width - EDGE - 4 - w, y - 11, w, 22, () -> open(new CreditsAndAttributionScreen(this)));
		c.text(Face.REGULAR, 14, credits, c.width - EDGE - 4 - w, y, Palette.mix(Palette.TEXT_MUTED, Palette.TEXT, hover));
	}

	@Override
	public boolean mouseClicked(MouseButtonEvent event, boolean doubleClick) {
		if (!Game.isLeft(event.button()) || ui.c == null) {
			return false;
		}
		if (Backdrop.stroll().goes()) {
			Backdrop.stroll().hurry();
			return true;
		}
		if (ui.click(ui.c.toDesign(event.x()), ui.c.toDesign(event.y()))) {
			return true;
		}
		turning = tab == Tab.WARDROBE;
		return turning;
	}

	@Override
	public boolean mouseReleased(MouseButtonEvent event) {
		turning = false;
		return true;
	}

	@Override
	public boolean mouseDragged(MouseButtonEvent event, double dx, double dy) {
		if (turning) {
			turnTo = null;
			turned -= ui.c.toDesign(dx) * 0.5F;
		}
		return turning;
	}

	@Override
	public boolean mouseScrolled(double x, double y, double scrollX, double scrollY) {
		if (tab == Tab.WARDROBE) {
			clothes.scroll((float) -scrollY * 92);
			return true;
		}
		if (tab == Tab.STATS) {
			statsPanel.scroll((float) -scrollY * 92);
			return true;
		}
		scroll = Math.clamp(scroll - (float) scrollY * 74, 0, scrollRoom);
		return true;
	}

	@Override
	public boolean keyPressed(KeyEvent event) {
		if (Backdrop.stroll().goes()) {
			if (event.key() == InputConstants.KEY_ESCAPE) {
				Backdrop.stroll().turnBack(SceneRenderer.INSTANCE.ground(Look.now()));
			}
			return true;
		}
		return ui.key(event);
	}

	/** Where a button is, in window pixels; for the client's own checks. */
	public float[] middleOf(String id) {
		return ui.middleOf(id);
	}

	/** Shows a tab by its place in the bar; for the client's own checks. */
	public void showTab(int index) {
		show(Tab.values()[index]);
	}
}
