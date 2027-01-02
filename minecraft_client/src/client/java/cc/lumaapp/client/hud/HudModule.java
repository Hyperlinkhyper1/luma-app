package cc.lumaapp.client.hud;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.media.NowPlaying;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Icon;
import java.time.LocalTime;
import java.time.format.DateTimeFormatter;
import java.time.format.FormatStyle;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Map;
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

/**
 * One thing the client can show while playing. Sizes are in pixels of the overlay, which are as large as the
 * pixels of the game's font on it. Parts that start in the same place stand next to each other there.
 */
public enum HudModule {
	FPS("fps", Icon.SPEED, true, 1, 0),
	CPS("cps", Icon.MOUSE, false, 1, 0),
	COORDINATES("coordinates", Icon.LOCATION, true, 0, 0),
	DIRECTION("direction", Icon.COMPASS, false, 0, 0),
	BIOME("biome", Icon.TREE, false, 0.5F, 0),
	DAYTIME("daytime", Icon.SUN, false, 0.5F, 0),
	DAY("day", Icon.TIMER, false, 1, 1),
	PING("ping", Icon.WIFI, false, 1, 1),
	CLOCK("clock", Icon.CLOCK, false, 1, 1),
	KEYSTROKES("keystrokes", Icon.KEYBOARD, false, 0, 0.5F),
	PLAYERS("players", Icon.FRIENDS, false, 0, 1),
	SPEED("speed", Icon.RUN, false, 0, 1),
	ARMOR("armor", Icon.SHIELD, false, 0, 1),
	SONG("song", Icon.MUSIC, false, 1, 0.14F);

	public static final float SMALLEST = 0.6F;
	public static final float LARGEST = 1.8F;
	static final int WHITE = 0xFFFFFFFF;
	static final int PALE = 0xFFD0E2FF;
	private static final int RED = 0xFFFF8080;
	private static final int GREEN = 0xFF8CF09A;
	private static final int SKY = 0xFF7FDCFF;
	private static final int YELLOW = 0xFFFFF2B3;
	private static final int AMBER = 0xFFFFD28A;
	private static final int PINK = 0xFFFFB0D4;
	private static final int KEY = 19;
	private static final int DURABILITY = 10;
	/** Where the parts stood before they were drawn as boxes along the edges. */
	private static final Map<String, float[]> OLD_STARTS = Map.ofEntries(
		Map.entry("fps", new float[] {0.008F, 0.012F}),
		Map.entry("coordinates", new float[] {0.008F, 0.062F}),
		Map.entry("ping", new float[] {0.008F, 0.168F}),
		Map.entry("clock", new float[] {0.992F, 0.012F}),
		Map.entry("cps", new float[] {0.008F, 0.218F}),
		Map.entry("keystrokes", new float[] {0.008F, 0.36F}),
		Map.entry("armor", new float[] {0.992F, 0.86F}),
		Map.entry("biome", new float[] {0.5F, 0.012F}),
		Map.entry("daytime", new float[] {0.992F, 0.056F}),
		Map.entry("players", new float[] {0.008F, 0.9F}),
		Map.entry("speed", new float[] {0.008F, 0.945F}),
		Map.entry("song", new float[] {0.992F, 0.16F}));

	/** What the text can be coloured in, as a row in the settings. The first one leaves every part its own colours. */
	public static final int[] COLORS = {0, WHITE, SKY, GREEN, YELLOW, PINK};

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

	/** Moves the parts of an older client's settings to the edges, unless the player had put them elsewhere. */
	public static void settleOld(Map<String, ClientConfig.Placement> hud) {
		for (HudModule module : values()) {
			ClientConfig.Placement placement = hud.get(module.id);
			float[] old = OLD_STARTS.get(module.id);
			if (placement == null || old == null) {
				continue;
			}
			if (Math.abs(placement.x - old[0]) < 0.0005F && Math.abs(placement.y - old[1]) < 0.0005F) {
				placement.x = module.startX;
				placement.y = module.startY;
			} else {
				placement.x = toEdge(placement.x);
				placement.y = toEdge(placement.y);
			}
		}
	}

	private static float toEdge(float share) {
		return share <= 0.02F ? 0 : share >= 0.98F ? 1 : share;
	}

	boolean isLines() {
		return this != KEYSTROKES && this != ARMOR && this != SONG;
	}

	/** Whether there is anything to show over the game; the editor always shows a module. */
	public boolean hasContent() {
		return switch (this) {
			case SONG -> NowPlaying.track() != null;
			case ARMOR -> !worn().isEmpty();
			default -> true;
		};
	}

	/** One line of a module: a square with an icon or a letter, and the value next to it. */
	private record Line(@Nullable PixelIcon icon, String sign, int signColor, String value, int color) {
		Line(PixelIcon icon, int color, String value) {
			this(icon, "", color, value, color);
		}
	}

	/** What a module that is made of lines shows now, or an example outside a world. */
	private Line[] lines() {
		Minecraft minecraft = Minecraft.getInstance();
		var player = minecraft.player;
		var connection = minecraft.getConnection();
		return switch (this) {
			case FPS -> one(PixelIcon.GAUGE, PALE, I18n.get("luma_client.hud.fps.value", minecraft.getFps()));
			case CPS -> one(PixelIcon.MOUSE, PINK,
				I18n.get("luma_client.hud.cps.value", Clicks.perSecond(true) + " | " + Clicks.perSecond(false)));
			case CLOCK -> one(PixelIcon.CLOCK, WHITE, DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).format(LocalTime.now()));
			case PING -> {
				var info = connection == null || player == null ? null : connection.getPlayerInfo(player.getUUID());
				int ping = info == null ? 0 : info.getLatency();
				yield one(PixelIcon.SIGNAL, ping < 120 ? GREEN : ping < 250 ? AMBER : RED, I18n.get("luma_client.hud.ping.value", ping));
			}
			case COORDINATES -> new Line[] {
				new Line(null, "X", RED, String.valueOf(player == null ? 128 : player.getBlockX()), RED),
				new Line(null, "Y", GREEN, String.valueOf(player == null ? 64 : player.getBlockY()), GREEN),
				new Line(null, "Z", SKY, String.valueOf(player == null ? -32 : player.getBlockZ()), SKY)
			};
			case DIRECTION -> one(PixelIcon.COMPASS, PALE, facing(player == null ? "south" : player.getDirection().getName()));
			case BIOME -> new Line[] {new Line(PixelIcon.TREE, "", GREEN, player == null
				? I18n.get("biome.minecraft.plains")
				: player.level().getBiome(player.blockPosition()).unwrapKey().map(key -> biome(key.identifier())).orElse("–"), WHITE)};
			case DAYTIME -> {
				long time = Math.floorMod(player == null ? 2100 : player.level().getOverworldClockTime(), 24000L);
				boolean day = time < 12500 || time >= 23500;
				yield one(day ? PixelIcon.SUN : PixelIcon.MOON, day ? YELLOW : SKY,
					String.format(Locale.ROOT, "%02d:%02d", (time / 1000 + 6) % 24, time % 1000 * 60 / 1000));
			}
			case DAY -> one(PixelIcon.CALENDAR, WHITE, I18n.get("luma_client.hud.day.value",
				player == null ? 12 : Math.floorDiv(player.level().getOverworldClockTime(), 24000L)));
			case PLAYERS -> one(PixelIcon.PERSON, PALE, players(minecraft, connection));
			case SPEED -> one(PixelIcon.SPEED, PALE, I18n.get("luma_client.hud.speed.value", String.format(Locale.ROOT, "%.1f",
				player == null ? 0 : Math.hypot(player.getX() - player.xo, player.getZ() - player.zo) * 20)));
			default -> new Line[0];
		};
	}

	private static Line[] one(PixelIcon icon, int color, String value) {
		return new Line[] {new Line(icon, color, value)};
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

	/** The colour the player chose for the text, or else the part's own. */
	static int tint(int own) {
		int chosen = COLORS[Math.floorMod(ClientConfig.get().hudColor, COLORS.length)];
		return chosen == 0 ? own : chosen;
	}

	/** The canvas the modules are drawn on, larger or smaller by the player's choice. */
	public static Canvas canvas(GuiGraphicsExtractor graphics) {
		return Canvas.pixels(graphics, Math.clamp(ClientConfig.get().hudSize, SMALLEST, LARGEST));
	}

	private static String facing(String direction) {
		return I18n.get("luma_client.hud.facing." + direction);
	}

	/** Width and height at this moment. */
	public float[] size(Canvas c) {
		return switch (this) {
			case KEYSTROKES -> new float[] {KEY * 3 + 2, KEY * 3 + 2};
			case ARMOR -> new float[] {
				Boxes.LINE + Boxes.GAP + Boxes.PADDING * 2 + Boxes.segmentsWidth(DURABILITY),
				wornOrExample().size() * (Boxes.LINE + Boxes.GAP) - Boxes.GAP
			};
			case SONG -> new float[] {SongPlayer.WIDTH, SongPlayer.HEIGHT};
			default -> {
				int width = 0;
				Line[] lines = lines();
				for (Line line : lines) {
					width = Math.max(width, c.pixelWidth(line.value));
				}
				yield new float[] {Boxes.LINE + Boxes.GAP + valueWidth(width), lines.length * Boxes.LINE};
			}
		};
	}

	/** The last column of a text is the empty one between two letters. */
	private static int valueWidth(int text) {
		return text - 1 + Boxes.PADDING * 2;
	}

	public void draw(Canvas c, float x, float y, float[] size) {
		switch (this) {
			case KEYSTROKES -> keys(c, x, y);
			case ARMOR -> armor(c, x, y, size[0]);
			case SONG -> SongPlayer.draw(c, x, y);
			default -> boxes(c, x, y, size[0]);
		}
	}

	/** Each line is as wide as its value, and the squares in front form one column. */
	private void boxes(Canvas c, float x, float y, float width) {
		Line[] lines = lines();
		int background = Boxes.background();
		boolean fromRight = lines.length > 1 && x + width >= c.width - 1;
		for (int i = 0; i < lines.length; i++) {
			Line line = lines[i];
			float top = y + i * Boxes.LINE;
			float value = valueWidth(c.pixelWidth(line.value));
			float left = fromRight ? x + width - value - Boxes.GAP - Boxes.LINE : x;
			boolean first = fromRight || i == 0;
			boolean last = fromRight || i == lines.length - 1;
			Boxes.box(c, left, top, Boxes.LINE, Boxes.LINE, background, first, last, false, false);
			if (line.icon != null) {
				line.icon.draw(c, left, top, Boxes.LINE, Boxes.LINE, 1, line.signColor);
			} else {
				c.pixelText(line.sign, left + 4, top + 3, line.signColor);
			}
			float valueX = left + Boxes.LINE + Boxes.GAP;
			Boxes.right(c, valueX, top, value, Boxes.LINE, background);
			c.pixelText(line.value, valueX + Boxes.PADDING, top + 3, tint(line.color));
		}
	}

	private static void keys(Canvas c, float x, float y) {
		var options = Minecraft.getInstance().options;
		int step = KEY + 1;
		key(c, x + step, y, KEY, options.keyUp);
		key(c, x, y + step, KEY, options.keyLeft);
		key(c, x + step, y + step, KEY, options.keyDown);
		key(c, x + step * 2, y + step, KEY, options.keyRight);
		key(c, x, y + step * 2, KEY * 3 + 2, options.keyJump);
	}

	private static void key(Canvas c, float x, float y, int width, KeyMapping mapping) {
		boolean down = mapping.isDown();
		Boxes.box(c, x, y, width, KEY, down ? 0xE6FFFFFF : Boxes.background());
		String name = c.fitPixels(mapping.getTranslatedKeyMessage().getString().toUpperCase(Locale.ROOT), width - 4);
		c.pixelText(name, x + (float) Math.ceil((width - c.pixelWidth(name) + 1) / 2.0), y + 6, down ? 0xFF101014 : tint(WHITE));
	}

	/** A worn piece or held tool, and how much of it is left. */
	private record Worn(PixelIcon icon, float left) {
	}

	private static List<Worn> worn() {
		var player = Minecraft.getInstance().player;
		List<Worn> worn = new ArrayList<>();
		if (player != null) {
			add(worn, PixelIcon.HELMET, player.getItemBySlot(EquipmentSlot.HEAD));
			add(worn, PixelIcon.CHESTPLATE, player.getItemBySlot(EquipmentSlot.CHEST));
			add(worn, PixelIcon.LEGGINGS, player.getItemBySlot(EquipmentSlot.LEGS));
			add(worn, PixelIcon.BOOTS, player.getItemBySlot(EquipmentSlot.FEET));
			add(worn, PixelIcon.SWORD, player.getItemBySlot(EquipmentSlot.MAINHAND));
		}
		return worn;
	}

	private static void add(List<Worn> worn, PixelIcon icon, ItemStack stack) {
		if (stack.isDamageableItem()) {
			worn.add(new Worn(icon, 1 - (float) stack.getDamageValue() / stack.getMaxDamage()));
		}
	}

	private static List<Worn> wornOrExample() {
		List<Worn> worn = worn();
		return !worn.isEmpty() ? worn : List.of(new Worn(PixelIcon.HELMET, 1), new Worn(PixelIcon.CHESTPLATE, 0.3F),
			new Worn(PixelIcon.LEGGINGS, 1), new Worn(PixelIcon.BOOTS, 0.8F));
	}

	private static void armor(Canvas c, float x, float y, float width) {
		int background = Boxes.background();
		float top = y;
		for (Worn piece : wornOrExample()) {
			Boxes.left(c, x, top, Boxes.LINE, Boxes.LINE, background);
			piece.icon.draw(c, x, top, Boxes.LINE, Boxes.LINE, 1, PALE);
			float barX = x + Boxes.LINE + Boxes.GAP;
			Boxes.right(c, barX, top, x + width - barX, Boxes.LINE, background);
			Boxes.segments(c, barX + Boxes.PADDING, top + 3, DURABILITY, 7, piece.left,
				piece.left > 0.5F ? GREEN : piece.left > 0.2F ? AMBER : RED);
			top += Boxes.LINE + Boxes.GAP;
		}
	}
}
