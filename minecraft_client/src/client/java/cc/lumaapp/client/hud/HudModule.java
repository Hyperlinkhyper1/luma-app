package cc.lumaapp.client.hud;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import java.time.LocalTime;
import java.time.format.DateTimeFormatter;
import java.time.format.FormatStyle;
import net.minecraft.client.KeyMapping;
import net.minecraft.client.Minecraft;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.world.entity.EquipmentSlot;
import net.minecraft.world.item.ItemStack;

/** One thing the client can show while playing. Sizes are in design units. */
public enum HudModule {
	FPS("fps", Icon.SPEED, true, 0.008F, 0.012F),
	COORDINATES("coordinates", Icon.LOCATION, true, 0.008F, 0.062F),
	PING("ping", Icon.WIFI, false, 0.008F, 0.168F),
	CLOCK("clock", Icon.CLOCK, false, 0.992F, 0.012F),
	CPS("cps", Icon.MOUSE, false, 0.008F, 0.218F),
	KEYSTROKES("keystrokes", Icon.KEYBOARD, false, 0.008F, 0.36F),
	ARMOR("armor", Icon.SHIELD, false, 0.992F, 0.86F);

	private static final float PADDING = 12;
	private static final float LINE = 34;
	private static final float TEXT = 19;
	private static final float KEY = 42;
	private static final EquipmentSlot[] WORN = {
		EquipmentSlot.HEAD, EquipmentSlot.CHEST, EquipmentSlot.LEGS, EquipmentSlot.FEET, EquipmentSlot.MAINHAND
	};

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

	/** Lines of text this module is made of, or none for one that draws itself. */
	private String[] lines() {
		Minecraft minecraft = Minecraft.getInstance();
		var player = minecraft.player;
		return switch (this) {
			case FPS -> new String[] {I18n.get("luma_client.hud.fps.value", minecraft.getFps())};
			case CPS -> new String[] {
				I18n.get("luma_client.hud.cps.value", Clicks.perSecond(true) + " | " + Clicks.perSecond(false))
			};
			case CLOCK -> new String[] {DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).format(LocalTime.now())};
			case PING -> {
				var connection = minecraft.getConnection();
				var info = connection == null || player == null ? null : connection.getPlayerInfo(player.getUUID());
				yield new String[] {I18n.get("luma_client.hud.ping.value", info == null ? 0 : info.getLatency())};
			}
			case COORDINATES -> player == null
				? new String[] {"X 128  Y 64  Z -32", facing("south")}
				: new String[] {
					"X " + player.getBlockX() + "  Y " + player.getBlockY() + "  Z " + player.getBlockZ(),
					facing(player.getDirection().getName())
				};
			default -> new String[0];
		};
	}

	private static String facing(String direction) {
		return I18n.get("luma_client.hud.facing." + direction);
	}

	/** Width and height at this moment. */
	public float[] size(Canvas c) {
		return switch (this) {
			case KEYSTROKES -> new float[] {KEY * 3 + 8, KEY * 3 + 8};
			case ARMOR -> new float[] {118, WORN.length * 38 + 12};
			default -> {
				float width = 0;
				String[] lines = lines();
				for (String line : lines) {
					width = Math.max(width, c.textWidth(Face.MEDIUM, TEXT, line));
				}
				yield new float[] {width + PADDING * 2, lines.length * 24 + LINE - 24};
			}
		};
	}

	public void draw(Canvas c, float x, float y, float[] size) {
		switch (this) {
			case KEYSTROKES -> keys(c, x, y);
			case ARMOR -> armor(c, x, y, size);
			default -> {
				c.rounded(x, y, size[0], size[1], 8, 0x8C17141F);
				String[] lines = lines();
				for (int i = 0; i < lines.length; i++) {
					c.text(Face.MEDIUM, TEXT, lines[i], x + PADDING, y + LINE / 2 + i * 24,
						i == 0 ? Palette.TEXT : Palette.TEXT_SECONDARY);
				}
			}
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
		c.rounded(x, y, width, KEY, 8, down ? Palette.ACCENT : 0x8C17141F);
		String name = mapping.getTranslatedKeyMessage().getString().toUpperCase(java.util.Locale.ROOT);
		c.centered(Face.BOLD, 17, c.fit(Face.BOLD, 17, name, width - 6), x + width / 2, y + KEY / 2,
			down ? Palette.ON_ACCENT : Palette.TEXT);
	}

	private static void armor(Canvas c, float x, float y, float[] size) {
		var player = Minecraft.getInstance().player;
		c.rounded(x, y, size[0], size[1], 8, 0x8C17141F);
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
}
