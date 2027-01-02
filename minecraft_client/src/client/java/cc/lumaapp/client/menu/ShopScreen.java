package cc.lumaapp.client.menu;

import cc.lumaapp.client.mc.Game;
import cc.lumaapp.client.mc.OwnScreen;
import cc.lumaapp.client.scene.Figure;
import cc.lumaapp.client.scene.Ground;
import cc.lumaapp.client.scene.Look;
import cc.lumaapp.client.scene.SceneRenderer;
import cc.lumaapp.client.scene.SceneState;
import cc.lumaapp.client.scene.Shop;
import cc.lumaapp.client.scene.ShopRoom;
import cc.lumaapp.client.scene.Walker;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import cc.lumaapp.client.wardrobe.Catalogue;
import cc.lumaapp.client.wardrobe.Cosmetic;
import cc.lumaapp.client.wardrobe.Dressing;
import cc.lumaapp.client.wardrobe.Emote;
import cc.lumaapp.client.wardrobe.LuminaShop;
import cc.lumaapp.client.wardrobe.Slot;
import cc.lumaapp.client.wardrobe.Wardrobe;
import cc.lumaapp.client.wardrobe.Worn;
import com.mojang.blaze3d.platform.InputConstants;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.EnumMap;
import java.util.List;
import java.util.Map;
import java.util.Random;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.input.KeyEvent;
import net.minecraft.client.input.MouseButtonEvent;
import net.minecraft.client.renderer.entity.state.AvatarRenderState;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.network.chat.Component;
import net.minecraft.util.Util;
import net.minecraft.world.entity.player.PlayerSkin;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import org.jspecify.annotations.Nullable;

/**
 * The inside of a shop in the village. The player walks around with the keys
 * or the mouse, looks at what the mannequins wear, and tries it on. Nothing
 * that is only tried on is saved or shown to others.
 */
public final class ShopScreen extends OwnScreen implements ShopPanel.Counter {
	private static final float FOV = 38;
	private static final float EDGE = 34;
	private static final float REACH = 2.1F;
	private static final float INSIDE_Z = 11.2F;
	private static final float MAT = 1.7F;
	private static final float LETTERS_A_SECOND = 38;

	/** A mannequin with what it wears today. */
	private record Doll(Shop.Stand stand, Cosmetic cosmetic, List<Worn> worn) {
	}

	private final LumaTitleScreen parent;
	private final Shop shop;
	private final Ui ui = new Ui();
	private final ShopPanel panel;
	private final Walker walker = new Walker(5.2F);
	private final List<Doll> dolls;
	private final PlayerSkin dollSkin = Figures.ownSkin("mannequin");
	private final PlayerSkin keeperSkin;
	private final List<Worn> uniform = new ArrayList<>();
	private final Map<Slot, Worn> tried = new EnumMap<>(Slot.class);
	private final boolean[] keys = new boolean[4];
	private final Vector3f eye = new Vector3f();
	private final Vector3f target = new Vector3f();
	private @Nullable SceneState scene;
	private @Nullable Question question;
	/** What happens once the player is where they were sent. */
	private @Nullable Runnable then;
	private boolean browsing;
	private boolean buying;
	private boolean inside;
	private boolean leaving;
	private boolean turning;
	private float turned;
	private float veil = 1;
	private float close;
	private float[] panelAt = new float[4];
	private String said = "";
	private long saidAt;
	private @Nullable Emote emote;
	private long emoteAt;
	private @Nullable Emote greeting;
	private long greetingAt;

	public ShopScreen(LumaTitleScreen parent, Shop shop) {
		super(Component.literal(shop.title));
		this.parent = parent;
		this.shop = shop;
		panel = new ShopPanel(ui, shop, this);
		keeperSkin = Figures.ownSkin("keeper_" + shop.id);
		dolls = today(shop);
		for (Map.Entry<String, String> piece : shop.uniform.entrySet()) {
			Cosmetic cosmetic = Catalogue.get().cosmetics.get(piece.getValue());
			Worn worn = cosmetic == null ? null : Worn.inShop(cosmetic, cosmetic.variants.getFirst());
			if (worn != null) {
				uniform.add(worn);
			}
		}
		walker.place(ShopRoom.MIDDLE, ShopRoom.FLOOR, ShopRoom.DOOR_Z, 180);
		walker.goStraightTo(ShopRoom.MIDDLE, 10.2F);
		aim(0, 1);
	}

	/** Other things are on show each day, all day long. */
	private static List<Doll> today(Shop shop) {
		List<Doll> dolls = new ArrayList<>();
		long day = LocalDate.now().toEpochDay();
		for (Shop.Stand stand : shop.stands) {
			List<Cosmetic> sold = ShopPanel.sold(stand.slot());
			if (sold.isEmpty()) {
				continue;
			}
			Random random = new Random(day * 31 + stand.slot().ordinal());
			int pick = Math.floorMod(random.nextInt(sold.size()) + stand.number() * (sold.size() / 2 + 1), sold.size());
			Cosmetic cosmetic = sold.get(pick);
			Worn worn = Worn.inShop(cosmetic, cosmetic.variants.get(random.nextInt(cosmetic.variants.size())));
			if (worn != null) {
				dolls.add(new Doll(stand, cosmetic, List.of(worn)));
			}
		}
		return dolls;
	}

	private static String t(String key, Object... values) {
		return I18n.get("luma_client.shop." + key, values);
	}

	@Override
	protected void init() {
	}

	@Override
	public void added() {
		say(t("hello." + shop.id));
		greeting = Catalogue.get().emotes.get("wave");
		greetingAt = Util.getMillis() + 500;
		LuminaShop.refresh().thenAcceptAsync(result -> {
			if (result == LuminaShop.Result.NO_LUMA && !browsing) {
				say(t("no_luma"));
			}
		}, minecraft);
	}

	@Override
	public void removed() {
		panel.close();
		SceneRenderer.INSTANCE.leaveShop();
	}

	@Override
	protected void draw(GuiGraphicsExtractor graphics) {
		Canvas c = new Canvas(graphics);
		ui.begin(c);
		LuminaShop.poll();
		Wardrobe.poll();
		c.gradient(0, 0, c.width + 1, c.height + 1, 0xFF17122A, 0xFF0C0919);
		boolean ready = SceneRenderer.INSTANCE.ready(shop);
		if (ready) {
			move(SceneRenderer.INSTANCE.ground(shop));
		}
		veil = Math.clamp(veil + (leaving ? ui.seconds() / 0.35F : ready ? -ui.seconds() / 0.5F : 0), 0, 1);
		SceneState view = view();
		if (ready) {
			scene = view;
			graphics.guiRenderState.addPicturesInPictureState(view);
			float aspect = c.width / c.height;
			for (int i = 0; i < dolls.size(); i++) {
				label(c, i, dolls.get(i), view, aspect);
			}
			keeper(c, view, aspect);
		}
		c.gradient(0, 0, c.width, 130, 0xCC0C0919, 0x000C0919);
		c.gradient(0, c.height - 220, c.width, 221, 0x000C0919, 0x990C0919);
		topBar(c);
		float slide = ui.ease("shop panel", browsing ? 1 : 0, 12);
		if (slide > 0.01F) {
			float h = Math.min(900, c.height - 130);
			float x = c.width - (EDGE + ShopPanel.WIDTH) * slide;
			panelAt = new float[] {x, 90, ShopPanel.WIDTH, h};
			if (browsing) {
				panel.draw(c, x, 90, ShopPanel.WIDTH, h);
			} else {
				ui.shut(() -> panel.draw(c, x, 90, ShopPanel.WIDTH, h));
			}
		} else {
			panelAt = new float[4];
		}
		speech(c, slide);
		if (question != null) {
			question.draw(c, ui, this::answer);
		}
		ui.end();
		if (veil > 0) {
			c.fill(0, 0, c.width + 1, c.height + 1, Palette.fade(0xFF0C0919, veil));
		}
	}

	@Override
	public void tick() {
		if (leaving && veil >= 1) {
			Backdrop.stroll().comeOutOf(shop, SceneRenderer.INSTANCE.ground(Look.now()));
			minecraft.gui.setScreen(parent);
		}
	}

	private void move(@Nullable Ground ground) {
		if (!minecraft.isWindowActive()) {
			java.util.Arrays.fill(keys, false);
		}
		boolean free = !leaving && question == null;
		float keyX = free ? (keys[3] ? 1 : 0) - (keys[2] ? 1 : 0) : 0;
		float keyZ = free ? (keys[1] ? 1 : 0) - (keys[0] ? 1 : 0) : 0;
		if (keyX != 0 || keyZ != 0) {
			then = null;
			emote = null;
			browsing = false;
			turned = 0;
		}
		boolean walked = walker.walks();
		walker.update(ground, ui.seconds(), keyX, keyZ, onRug() ? "wool" : "wood");
		if (!walker.walks() && then != null) {
			Runnable next = then;
			then = null;
			next.run();
		} else if (walked && !walker.walks() && !browsing && !leaving) {
			emote = null;
		}
		inside |= walker.z() < INSIDE_Z;
		if (inside && !leaving && keyZ > 0 && walker.z() > INSIDE_Z + 1 && Math.abs(walker.x() - ShopRoom.MIDDLE) < MAT) {
			leave();
		}
	}

	private boolean onRug() {
		return walker.y() > ShopRoom.FLOOR + 0.03F;
	}

	/** Brings the camera to where it should be: over the room, or close to the player in front of the panel. */
	private void aim(float seconds, float part) {
		close += ((browsing ? 1 : 0) - close) * (1 - (float) Math.exp(-seconds * 5));
		float x = walker.x();
		float z = walker.z();
		float middle = ShopRoom.MIDDLE;
		Vector3f wideTarget = new Vector3f(middle + (x - middle) * 0.45F, ShopRoom.FLOOR + 0.9F, 5.6F + (z - 6.5F) * 0.38F);
		Vector3f wideEye = new Vector3f(wideTarget).add(0, 7.4F, 12.4F);
		Vector3f nearTarget = new Vector3f(x + 1.15F, ShopRoom.FLOOR + 1.05F, z);
		Vector3f nearEye = new Vector3f(x + 0.9F, ShopRoom.FLOOR + 2.5F, z + 5.9F);
		target.lerp(wideTarget.lerp(nearTarget, close), part);
		eye.lerp(wideEye.lerp(nearEye, close), part);
	}

	private SceneState view() {
		aim(ui.seconds(), 1 - (float) Math.exp(-ui.seconds() * 6));
		List<Figure> figures = new ArrayList<>();
		long now = Util.getMillis();

		AvatarRenderState player = Figures.player();
		walker.pose(player);
		player.bodyRot += turned;
		double played = (now - emoteAt) / 1000.0;
		if (emote != null && played > emote.length) {
			emote = null;
		}
		Dressing.dress(player, Wardrobe.wornWith(tried.values()), emote, played);
		figures.add(new Figure(player, walker.x(), walker.y(), walker.z(), true));

		AvatarRenderState keeper = Figures.wearing(keeperSkin, now / 50.0F);
		float towards = (float) Math.toDegrees(Math.atan2(-(walker.x() - ShopRoom.KEEPER_X), walker.z() - ShopRoom.KEEPER_Z));
		keeper.bodyRot = ui.ease("keeper turns", Math.clamp(towards, -150, 60), 4);
		keeper.yRot = Math.clamp(towards - keeper.bodyRot, -50, 50);
		double greeted = (now - greetingAt) / 1000.0;
		if (greeting != null && greeted > greeting.length) {
			greeting = null;
		}
		Dressing.dress(keeper, uniform, greeted < 0 ? null : greeting, greeted);
		figures.add(new Figure(keeper, ShopRoom.KEEPER_X, ShopRoom.FLOOR, ShopRoom.KEEPER_Z, false));

		for (Doll doll : dolls) {
			AvatarRenderState state = Figures.wearing(dollSkin, 0);
			state.bodyRot = doll.stand.yaw();
			Dressing.dress(state, doll.worn, null, 0);
			figures.add(new Figure(state, doll.stand.x(), doll.stand.y(), doll.stand.z(), false));
		}
		return new SceneState(width, height, shop, new Matrix4f().lookAt(eye, target, new Vector3f(0, 1, 0)), FOV, figures, new float[0]);
	}

	/** Where someone is on screen: the left, top, right and bottom edge, or null when they are not. */
	private static float @Nullable [] box(Canvas c, SceneState view, float aspect, float x, float y, float z) {
		float[] head = SceneRenderer.project(view, x, y + 2.05F, z, aspect);
		float[] feet = SceneRenderer.project(view, x, y, z, aspect);
		if (head == null || feet == null) {
			return null;
		}
		float h = (feet[1] - head[1]) * c.height;
		float middle = (head[0] + feet[0]) / 2 * c.width;
		return new float[] {middle - h * 0.3F, head[1] * c.height, middle + h * 0.3F, feet[1] * c.height};
	}

	private void label(Canvas c, int number, Doll doll, SceneState view, float aspect) {
		Shop.Stand stand = doll.stand;
		float[] at = box(c, view, aspect, stand.x(), stand.y(), stand.z());
		if (at == null || leaving) {
			return;
		}
		boolean near = !browsing && nearest() == doll;
		float hover = browsing ? 0
			: ui.area("stand " + number, doll.cosmetic.name(), at[0], at[1], at[2] - at[0], at[3] - at[1], () -> lookAt(doll));
		float show = Math.max(hover, ui.ease("near " + number, near ? 1 : 0, 14));
		if (show < 0.02F) {
			return;
		}
		LuminaShop.Wallet wallet = LuminaShop.wallet();
		Integer price = wallet == null ? null : wallet.priceOf(doll.cosmetic);
		boolean owned = Wardrobe.owns(doll.cosmetic);
		String name = doll.cosmetic.name();
		String key = near ? "E" : "";
		float keyWidth = near ? 30 : 0;
		float w = Math.max(c.textWidth(Face.MEDIUM, 17, name) + 28, 110) + keyWidth;
		float h = owned || price != null ? 54 : 34;
		float x = (at[0] + at[2]) / 2 - w / 2;
		float y = Math.max(84, at[1] - h - 10);
		c.alpha(show);
		c.rounded(x, y, w, h, 11, 0xE617141F);
		c.outline(x, y, w, h, 11, 1.5F, Palette.ACCENT);
		float middle = x + (w + keyWidth) / 2;
		c.centered(Face.MEDIUM, 17, name, middle, y + 17, Palette.TEXT);
		if (owned) {
			c.centered(Face.MEDIUM, 14, t("yours"), middle, y + 38, Palette.SUCCESS);
		} else if (price != null) {
			ShopPanel.price(c, price, middle, y + 38, 14, Palette.TEXT_SECONDARY);
		}
		if (near) {
			c.rounded(x + 9, y + h / 2 - 12, 24, 24, 6, Palette.ACCENT);
			c.centered(Face.BOLD, 15, key, x + 21, y + h / 2, Palette.ON_ACCENT);
		}
		c.alpha(1);
	}

	private void keeper(Canvas c, SceneState view, float aspect) {
		float[] at = box(c, view, aspect, ShopRoom.KEEPER_X, ShopRoom.FLOOR, ShopRoom.KEEPER_Z);
		if (at != null && !browsing && !leaving) {
			ui.area("keeper", t("keeper." + shop.id), at[0], at[1], at[2] - at[0], at[3] - at[1], () -> walkTo(
				ShopRoom.CHAT_X, ShopRoom.CHAT_Z, this::chat));
		}
	}

	private @Nullable Doll nearest() {
		if (walker.walks()) {
			return null;
		}
		Doll best = null;
		float closest = Math.min(REACH, toKeeper());
		for (Doll doll : dolls) {
			float away = (float) Math.hypot(doll.stand.frontX() - walker.x(), doll.stand.frontZ() - walker.z());
			if (away < closest) {
				closest = away;
				best = doll;
			}
		}
		return best;
	}

	private float toKeeper() {
		return (float) Math.hypot(walker.x() - ShopRoom.KEEPER_X, walker.z() - ShopRoom.KEEPER_Z);
	}

	private void walkTo(float x, float z, @Nullable Runnable arrived) {
		Ground ground = SceneRenderer.INSTANCE.ground(shop);
		if (ground == null || leaving) {
			return;
		}
		browsing = false;
		emote = null;
		turned = 0;
		walker.stop();
		walker.goTo(ground, x, z);
		then = arrived;
	}

	private void lookAt(Doll doll) {
		walkTo(doll.stand.frontX(), doll.stand.frontZ(), () -> {
			panel.show(doll.cosmetic);
			browsing = true;
			tryOn(doll.cosmetic, doll.worn.getFirst().variant());
		});
	}

	private void chat() {
		walker.faceTo(ShopRoom.KEEPER_X, ShopRoom.KEEPER_Z);
		say(t("chat." + shop.id));
		greeting = Catalogue.get().emotes.get("bow");
		greetingAt = Util.getMillis();
	}

	private void leave() {
		if (!leaving) {
			leaving = true;
			browsing = false;
			then = null;
			walker.stop();
			Ground ground = SceneRenderer.INSTANCE.ground(shop);
			if (ground != null) {
				walker.goTo(ground, ShopRoom.MIDDLE, ShopRoom.DOOR_Z);
			}
		}
	}

	@Override
	public @Nullable Worn tried(Slot slot) {
		return tried.get(slot);
	}

	@Override
	public void tryOn(Cosmetic cosmetic, String variant) {
		Worn worn = Worn.inShop(cosmetic, variant);
		if (worn != null) {
			tried.put(cosmetic.slot, worn);
			Walker.play("item.armor.equip_leather", 0.4F, 1.1F);
			show(cosmetic.slot);
		}
	}

	@Override
	public void putBack(Slot slot) {
		tried.remove(slot);
	}

	@Override
	public void show(Slot slot) {
		turned = 0;
		walker.face(slot.behind() ? 155 : 12);
	}

	@Override
	public boolean buying() {
		return buying;
	}

	@Override
	public void buy(Cosmetic cosmetic, String variant, int price) {
		LuminaShop.Wallet wallet = LuminaShop.wallet();
		if (wallet == null || buying) {
			return;
		}
		question = new Question(
			t("buy_title", cosmetic.name()),
			t("forever") + " " + t("after", LumaTitleScreen.number(wallet.balance()), LumaTitleScreen.number(wallet.balance() - price)),
			t("buy_for", LumaTitleScreen.number(price)),
			() -> pay(cosmetic, variant, price), () -> {
			});
	}

	private void pay(Cosmetic cosmetic, String variant, int price) {
		buying = true;
		LuminaShop.buy(cosmetic, price).thenAcceptAsync(result -> {
			buying = false;
			switch (result) {
				case BOUGHT -> {
					tried.remove(cosmetic.slot);
					Wardrobe.wear(cosmetic, variant);
					Walker.play("entity.player.levelup", 0.35F, 1.3F);
					emote = Catalogue.get().emotes.get("cheer");
					emoteAt = Util.getMillis();
					say(t("bought", cosmetic.name()));
				}
				case TOO_LITTLE -> say(t("too_little"));
				case PRICE_CHANGED -> say(t("price_changed"));
				case NO_LUMA -> say(t("no_luma"));
				case FAILED -> say(t("failed"));
			}
		}, minecraft);
	}

	private void answer(Runnable action) {
		question = null;
		action.run();
	}

	@Override
	public void close() {
		browsing = false;
		walker.face(0);
	}

	private void topBar(Canvas c) {
		float middle = 38;
		ui.iconButton("leave", Icon.CHEVRON_LEFT, t("leave"), EDGE + 18, middle, this::leave);
		c.text(Face.BOLD, 25, shop.title, EDGE + 52, middle - 9, Palette.TEXT);
		c.text(Face.REGULAR, 15, t("sells." + shop.id), EDGE + 52, middle + 15, Palette.TEXT_SECONDARY);
		LuminaShop.Wallet wallet = LuminaShop.wallet();
		if (wallet != null) {
			String balance = LumaTitleScreen.number(wallet.balance());
			float w = c.textWidth(Face.MEDIUM, 19, balance) + 62;
			c.panel(c.width - EDGE - w, middle - 21, w, 42, 21);
			c.crescent(c.width - EDGE - w + 26, middle, 10, ShopPanel.COIN);
			c.text(Face.MEDIUM, 19, balance, c.width - EDGE - w + 44, middle, Palette.TEXT);
		}
	}

	private void say(String line) {
		said = line;
		saidAt = Util.getMillis();
	}

	/** What the shopkeeper says, letter by letter, in the room the panel leaves. */
	private void speech(Canvas c, float slide) {
		float seconds = (Util.getMillis() - saidAt) / 1000.0F;
		int letters = said.codePointCount(0, said.length());
		float gone = seconds - letters / LETTERS_A_SECOND - 6;
		float show = Math.clamp(Math.min(seconds * 6, 1 - gone * 3), 0, 1);
		if (show <= 0.01F || said.isEmpty()) {
			return;
		}
		float room = c.width - (EDGE + ShopPanel.WIDTH) * slide;
		float w = Math.min(680, room - 2 * EDGE);
		List<String> lines = c.wrap(Face.MEDIUM, 20, said, w - 72, 4);
		float h = 50 + lines.size() * 29;
		float x = (room - w) / 2;
		float y = c.height - 56 - h;
		String name = t("keeper." + shop.id);
		float nameWidth = c.textWidth(Face.BOLD, 17, name) + 34;
		c.alpha(show);
		c.rounded(x, y, w, h, 28, 0xF5F4EEFF);
		c.rounded(x + 26, y - 18, nameWidth, 36, 18, Palette.ACCENT);
		c.centered(Face.BOLD, 17, name, x + 26 + nameWidth / 2, y, Palette.ON_ACCENT);
		int left = (int) (seconds * LETTERS_A_SECOND);
		float line = y + 40;
		for (String text : lines) {
			int count = text.codePointCount(0, text.length());
			if (left <= 0) {
				break;
			}
			c.text(Face.MEDIUM, 20, left >= count ? text : text.substring(0, text.offsetByCodePoints(0, left)), x + 36, line, 0xFF2A2440);
			left -= count;
			line += 29;
		}
		c.alpha(1);
	}

	@Override
	public boolean mouseClicked(MouseButtonEvent event, boolean doubleClick) {
		if (!Game.isLeft(event.button()) || ui.c == null) {
			return false;
		}
		float x = ui.c.toDesign(event.x());
		float y = ui.c.toDesign(event.y());
		if (ui.click(x, y) || question != null || leaving) {
			return true;
		}
		if (x >= panelAt[0] && y >= panelAt[1] && x < panelAt[0] + panelAt[2] && y < panelAt[1] + panelAt[3]) {
			return true;
		}
		if (browsing) {
			turning = true;
			return true;
		}
		if (scene != null) {
			float[] at = SceneRenderer.onGround(scene, x / ui.c.width, y / ui.c.height, ShopRoom.FLOOR, ui.c.width / ui.c.height);
			if (at != null) {
				boolean out = at[1] > INSIDE_Z + 1 && Math.abs(at[0] - ShopRoom.MIDDLE) < MAT;
				walkTo(at[0], at[1], out ? this::leave : null);
			}
		}
		return true;
	}

	@Override
	public boolean mouseReleased(MouseButtonEvent event) {
		turning = false;
		ui.release();
		return true;
	}

	@Override
	public boolean mouseDragged(MouseButtonEvent event, double dx, double dy) {
		if (turning && ui.c != null) {
			turned -= ui.c.toDesign(dx) * 0.5F;
		}
		return turning;
	}

	@Override
	public boolean mouseScrolled(double x, double y, double scrollX, double scrollY) {
		if (browsing && question == null) {
			panel.scroll((float) -scrollY * 92);
		}
		return true;
	}

	/** Which of forward, back, left and right a key is, or -1. */
	private int direction(KeyEvent event) {
		var options = minecraft.options;
		if (event.key() == InputConstants.KEY_UP || options.keyUp.matches(event)) {
			return 0;
		}
		if (event.key() == InputConstants.KEY_DOWN || options.keyDown.matches(event)) {
			return 1;
		}
		if (event.key() == InputConstants.KEY_LEFT || options.keyLeft.matches(event)) {
			return 2;
		}
		return event.key() == InputConstants.KEY_RIGHT || options.keyRight.matches(event) ? 3 : -1;
	}

	@Override
	public boolean keyPressed(KeyEvent event) {
		if (event.key() == InputConstants.KEY_ESCAPE) {
			if (question != null) {
				answer(question.otherwise());
			} else if (browsing) {
				close();
			} else {
				leave();
			}
			return true;
		}
		if (ui.key(event) || question != null) {
			return true;
		}
		int direction = direction(event);
		if (direction >= 0) {
			keys[direction] = true;
			return true;
		}
		if (event.key() == InputConstants.KEY_E && !browsing && !leaving) {
			Doll doll = nearest();
			if (doll != null) {
				lookAt(doll);
			} else if (toKeeper() < REACH) {
				chat();
			}
			return true;
		}
		return false;
	}

	@Override
	public boolean keyReleased(KeyEvent event) {
		int direction = direction(event);
		if (direction >= 0) {
			keys[direction] = false;
		}
		return true;
	}

	@Override
	public void onClose() {
		leave();
	}

	/** Where a button is, in window pixels; for the client's own checks. */
	public float[] middleOf(String id) {
		return ui.middleOf(id);
	}

	/** Where the player is in the shop; for the client's own checks. */
	public Walker walker() {
		return walker;
	}

	/** Whether what is sold is on screen; for the client's own checks. */
	public boolean browsing() {
		return browsing;
	}
}
