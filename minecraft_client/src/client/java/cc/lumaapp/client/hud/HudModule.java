package cc.lumaapp.client.hud;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.media.Artwork;
import cc.lumaapp.client.media.NowPlaying;
import cc.lumaapp.client.media.Track;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import java.time.LocalTime;
import java.time.format.DateTimeFormatter;
import java.time.format.FormatStyle;
import java.util.Locale;
import net.minecraft.client.KeyMapping;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.multiplayer.ClientPacketListener;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.locale.Language;
import net.minecraft.resources.Identifier;
import net.minecraft.world.entity.EquipmentSlot;
import net.minecraft.world.item.ItemStack;
import org.jspecify.annotations.Nullable;

/** One thing the client can show while playing. Sizes are in design units. */
public enum HudModule {
	FPS("fps", Icon.SPEED, true, 0.008F, 0.012F),
	COORDINATES("coordinates", Icon.LOCATION, true, 0.008F, 0.062F),
	PING("ping", Icon.WIFI, false, 0.008F, 0.168F),
	CLOCK("clock", Icon.CLOCK, false, 0.992F, 0.012F),
	CPS("cps", Icon.MOUSE, false, 0.008F, 0.218F),
	KEYSTROKES("keystrokes", Icon.KEYBOARD, false, 0.008F, 0.36F),
	ARMOR("armor", Icon.SHIELD, false, 0.992F, 0.86F),
	BIOME("biome", Icon.TREE, false, 0.5F, 0.012F),
	DAYTIME("daytime", Icon.SUN, false, 0.992F, 0.056F),
	PLAYERS("players", Icon.FRIENDS, false, 0.008F, 0.9F),
	SPEED("speed", Icon.RUN, false, 0.008F, 0.945F),
	SONG("song", Icon.MUSIC, false, 0.992F, 0.16F);

	public static final float SMALLEST = 0.6F;
	public static final float LARGEST = 1.8F;
	private static final int BLUE = 0xFF7CC7FF;
	private static final int PINK = 0xFFFF9CC8;
	private static final float PADDING = 11;
	private static final float BOX = 34;
	private static final float LINE = 34;
	/** The height of each line in a module that has more of them. */
	private static final float CLOSE_LINE = 28;
	private static final float TEXT = 19;
	private static final float KEY = 42;
	private static final float SONG_WIDTH = 380;
	private static final float COVER = 72;
	private static final byte[] NO_COVER = {};
	private static final EquipmentSlot[] WORN = {
		EquipmentSlot.HEAD, EquipmentSlot.CHEST, EquipmentSlot.LEGS, EquipmentSlot.FEET, EquipmentSlot.MAINHAND
	};

	/** What the text can be coloured in; the settings show these as a row. */
	public static final int[] COLORS = {Palette.TEXT, Palette.ACCENT, BLUE, Palette.SUCCESS, Palette.WARNING, PINK};

	public final String id;
	public final Icon icon;
	private final boolean onAtFirst;
	private final float startX;
	private final float startY;

	HudModule(String id, Icon icon, boolean onAtFirst, float startX, float startY) {
		this.id = id;
		this.icon = icon;
		this.onAtFirst = onAtFirst;
		this.startX = startX;
		this.startY = startY;
	}

	public String title() {
		return I18n.get("luma_client.hud." + id);
	}

	public ClientConfig.Placement placement() {
		return ClientConfig.get().hud.computeIfAbsent(id, key -> new ClientConfig.Placement(onAtFirst, startX, startY));
	}

	/** Whether there is anything to show over the game; the editor always shows a module. */
	public boolean hasContent() {
		return this != SONG || NowPlaying.track() != null;
	}

	/** One line of a module: a box with an icon or a letter, and the value next to it. */
	private record Line(@Nullable Icon icon, String sign, int tint, String value) {
		Line(Icon icon, int tint, String value) {
			this(icon, "", tint, value);
		}
	}

	/** What a module that is made of lines shows now, or an example outside a world. */
	private Line[] lines() {
		Minecraft minecraft = Minecraft.getInstance();
		var player = minecraft.player;
		var connection = minecraft.getConnection();
		return switch (this) {
			case FPS -> one(Palette.ACCENT, I18n.get("luma_client.hud.fps.value", minecraft.getFps()));
			case CPS -> one(PINK, I18n.get("luma_client.hud.cps.value", Clicks.perSecond(true) + " | " + Clicks.perSecond(false)));
			case CLOCK -> one(BLUE, DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).format(LocalTime.now()));
			case PING -> {
				var info = connection == null || player == null ? null : connection.getPlayerInfo(player.getUUID());
				yield one(Palette.SUCCESS, I18n.get("luma_client.hud.ping.value", info == null ? 0 : info.getLatency()));
			}
			case COORDINATES -> new Line[] {
				new Line(null, "X", Palette.DANGER, String.valueOf(player == null ? 128 : player.getBlockX())),
				new Line(null, "Y", Palette.SUCCESS, String.valueOf(player == null ? 64 : player.getBlockY())),
				new Line(null, "Z", BLUE, String.valueOf(player == null ? -32 : player.getBlockZ())),
				new Line(Icon.COMPASS, Palette.TEXT_SECONDARY, facing(player == null ? "south" : player.getDirection().getName()))
			};
			case BIOME -> one(Palette.SUCCESS, player == null
				? I18n.get("biome.minecraft.plains")
				: player.level().getBiome(player.blockPosition()).unwrapKey().map(key -> biome(key.identifier())).orElse("–"));
			case DAYTIME -> {
				long time = Math.floorMod(player == null ? 2100 : player.level().getOverworldClockTime(), 24000L);
				boolean day = time < 12500 || time >= 23500;
				yield new Line[] {new Line(day ? Icon.SUN : Icon.MOON, day ? Palette.WARNING : BLUE,
					String.format(Locale.ROOT, "%02d:%02d", (time / 1000 + 6) % 24, time % 1000 * 60 / 1000))};
			}
			case PLAYERS -> one(BLUE, players(minecraft, connection));
			case SPEED -> one(Palette.WARNING, I18n.get("luma_client.hud.speed.value", String.format(Locale.ROOT, "%.1f",
				player == null ? 0 : Math.hypot(player.getX() - player.xo, player.getZ() - player.zo) * 20)));
			default -> new Line[0];
		};
	}

	private Line[] one(int tint, String value) {
		return new Line[] {new Line(icon, tint, value)};
	}

	/** A biome of a mod or data pack may have no name, so that one is made from its id. */
	private static String biome(Identifier id) {
		String key = id.toLanguageKey("biome");
		if (Language.getInstance().has(key)) {
			return I18n.get(key);
		}
		String name = id.getPath().substring(id.getPath().lastIndexOf('/') + 1).replace('_', ' ');
		return name.isEmpty() ? name : name.substring(0, 1).toUpperCase(Locale.ROOT) + name.substring(1);
	}

	/** Who is online, and out of how many when the server said so in the server list. */
	private static String players(Minecraft minecraft, @Nullable ClientPacketListener connection) {
		if (connection == null) {
			return "1/8";
		}
		int most = 0;
		if (minecraft.getSingleplayerServer() != null) {
			most = minecraft.getSingleplayerServer().getMaxPlayers();
		} else if (connection.getServerData() != null && connection.getServerData().players != null) {
			most = connection.getServerData().players.max();
		}
		int online = connection.getOnlinePlayers().size();
		return most > 0 ? online + "/" + most : String.valueOf(online);
	}

	private static int background() {
		return Palette.fade(0xFF17141F, ClientConfig.get().hudBackground);
	}

	private static int color() {
		return COLORS[Math.floorMod(ClientConfig.get().hudColor, COLORS.length)];
	}

	/** The canvas the modules are drawn on, larger or smaller by the player's choice. */
	public static Canvas canvas(GuiGraphicsExtractor graphics) {
		return new Canvas(graphics, Math.clamp(ClientConfig.get().hudSize, SMALLEST, LARGEST));
	}

	private static String facing(String direction) {
		return I18n.get("luma_client.hud.facing." + direction);
	}

	/** Width and height at this moment. */
	public float[] size(Canvas c) {
		return switch (this) {
			case KEYSTROKES -> new float[] {KEY * 3 + 8, KEY * 3 + 8};
			case ARMOR -> new float[] {118, WORN.length * 38 + 12};
			case SONG -> new float[] {SONG_WIDTH, COVER + 28};
			default -> {
				float width = 0;
				Line[] lines = lines();
				for (Line line : lines) {
					width = Math.max(width, c.textWidth(Face.MEDIUM, TEXT, line.value));
				}
				yield new float[] {BOX + width + PADDING * 2, lines.length == 1 ? LINE : lines.length * CLOSE_LINE};
			}
		};
	}

	public void draw(Canvas c, float x, float y, float[] size) {
		switch (this) {
			case KEYSTROKES -> keys(c, x, y);
			case ARMOR -> armor(c, x, y, size);
			case SONG -> song(c, x, y, size);
			default -> boxes(c, x, y, size);
		}
	}

	private void boxes(Canvas c, float x, float y, float[] size) {
		Line[] lines = lines();
		float step = size[1] / lines.length;
		int border = Palette.fade(0x59ECEAF4, ClientConfig.get().hudBackground * 1.8F);
		c.rounded(x, y, size[0], size[1], 8, background());
		c.outline(x, y, size[0], size[1], 8, 1, border);
		c.fill(x + BOX, y + 1, 1, size[1] - 2, border);
		for (int i = 0; i < lines.length; i++) {
			Line line = lines[i];
			float middle = y + step * (i + 0.5F);
			if (i > 0) {
				c.fill(x + 1, y + step * i, size[0] - 2, 1, border);
			}
			if (line.icon != null) {
				c.icon(line.icon, x + BOX / 2, middle, 20, line.tint);
			} else {
				c.centered(Face.BOLD, 18, line.sign, x + BOX / 2, middle, line.tint);
			}
			c.text(Face.MEDIUM, TEXT, line.value, x + BOX + PADDING, middle, color());
		}
	}

	private static void keys(Canvas c, float x, float y) {
		var options = Minecraft.getInstance().options;
		key(c, x + KEY + 4, y, KEY, options.keyUp);
		key(c, x, y + KEY + 4, KEY, options.keyLeft);
		key(c, x + KEY + 4, y + KEY + 4, KEY, options.keyDown);
		key(c, x + (KEY + 4) * 2, y + KEY + 4, KEY, options.keyRight);
		key(c, x, y + (KEY + 4) * 2, KEY * 3 + 8, options.keyJump);
	}

	private static void key(Canvas c, float x, float y, float width, KeyMapping mapping) {
		boolean down = mapping.isDown();
		c.rounded(x, y, width, KEY, 8, down ? Palette.ACCENT : background());
		String name = mapping.getTranslatedKeyMessage().getString().toUpperCase(Locale.ROOT);
		c.centered(Face.BOLD, 17, c.fit(Face.BOLD, 17, name, width - 6), x + width / 2, y + KEY / 2,
			down ? Palette.ON_ACCENT : color());
	}

	private static void armor(Canvas c, float x, float y, float[] size) {
		var player = Minecraft.getInstance().player;
		c.rounded(x, y, size[0], size[1], 8, background());
		for (int i = 0; i < WORN.length; i++) {
			float middle = y + 6 + 19 + i * 38;
			ItemStack stack = player == null ? ItemStack.EMPTY : player.getItemBySlot(WORN[i]);
			if (stack.isEmpty()) {
				c.text(Face.MEDIUM, TEXT, "–", x + 24, middle, Palette.TEXT_MUTED);
				continue;
			}
			float side = 32 * c.unit / Minecraft.getInstance().getWindow().getGuiScale();
			c.graphics.pose().pushMatrix();
			c.graphics.pose().translate(c.guiExact(x + 8), c.guiExact(middle - 16));
			c.graphics.pose().scale(side / 16.0F, side / 16.0F);
			c.graphics.item(stack, 0, 0);
			c.graphics.pose().popMatrix();
			if (stack.isDamageableItem()) {
				int left = stack.getMaxDamage() - stack.getDamageValue();
				float share = (float) left / stack.getMaxDamage();
				c.text(Face.MEDIUM, TEXT, String.valueOf(left), x + 50, middle,
					share > 0.5F ? Palette.SUCCESS : share > 0.2F ? Palette.WARNING : Palette.DANGER);
			} else if (stack.getCount() > 1) {
				c.text(Face.MEDIUM, TEXT, String.valueOf(stack.getCount()), x + 50, middle, Palette.TEXT);
			}
		}
	}

	/** What the editor shows while nothing plays. */
	private static Track exampleSong() {
		return new Track(I18n.get("luma_client.hud.song.title"), I18n.get("luma_client.hud.song.artist"), "", true,
			46_000, 193_000, System.currentTimeMillis(), false, false, NO_COVER);
	}

	private static void song(Canvas c, float x, float y, float[] size) {
		Track playing = NowPlaying.track();
		Track track = playing == null ? exampleSong() : playing;
		var cover = Artwork.CURRENT.of(track);
		int tint = Artwork.CURRENT.color();
		float strength = ClientConfig.get().hudBackground;
		c.rounded(x, y, size[0], size[1], 14, background());
		c.rounded(x, y, size[0], size[1], 14, Palette.fade(tint, 0.4F * strength), Palette.fade(tint, 0.08F * strength));
		c.outline(x, y, size[0], size[1], 14, 1, Palette.fade(0x59ECEAF4, strength));
		float coverX = x + 14;
		float coverY = y + 14;
		if (cover != null) {
			c.image(cover, coverX, coverY, COVER, COVER);
		} else {
			c.fill(coverX, coverY, COVER, COVER, 0x26FFFFFF);
		}
		if (!track.playing()) {
			c.fill(coverX, coverY, COVER, COVER, 0x99000000);
			c.icon(Icon.PAUSE, coverX + COVER / 2, coverY + COVER / 2, 34, 0xFFFFFFFF);
		} else if (cover == null) {
			c.icon(Icon.MUSIC, coverX + COVER / 2, coverY + COVER / 2, 32, Palette.TEXT_SECONDARY);
		}

		float left = coverX + COVER + 16;
		float right = x + size[0] - 16;
		boolean timed = track.durationMs() > 0;
		float titleY = y + (timed ? 28 : 38);
		c.text(Face.MEDIUM, 18, c.fit(Face.MEDIUM, 18, track.title(), right - left), left, titleY, color());
		c.text(Face.REGULAR, 15, c.fit(Face.REGULAR, 15, track.by(), right - left), left, titleY + 24, Palette.TEXT_SECONDARY);
		if (timed) {
			long now = track.positionNow();
			String total = Track.clock(track.durationMs());
			float barY = y + 78;
			float room = c.textWidth(Face.REGULAR, 14, total.replaceAll("\\d", "0")) + 10;
			c.text(Face.REGULAR, 14, Track.clock(now), left, barY, Palette.TEXT_SECONDARY);
			c.right(Face.REGULAR, 14, total, right, barY, Palette.TEXT_SECONDARY);
			float length = right - left - room * 2;
			c.rounded(left + room, barY - 2.5F, length, 5, 2.5F, 0x33FFFFFF);
			c.rounded(left + room, barY - 2.5F, Math.max(5, length * now / track.durationMs()), 5, 2.5F, tint);
		}
	}
}
