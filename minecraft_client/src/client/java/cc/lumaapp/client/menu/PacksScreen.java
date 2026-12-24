package cc.lumaapp.client.menu;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.mc.Game;
import cc.lumaapp.client.packs.PackKind;
import cc.lumaapp.client.ui.Canvas;
import cc.lumaapp.client.ui.Face;
import cc.lumaapp.client.ui.Icon;
import cc.lumaapp.client.ui.Palette;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.TreeMap;
import java.util.stream.Collectors;
import java.util.stream.Stream;
import net.minecraft.ChatFormatting;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.gui.screens.packs.PackSelectionModel;
import net.minecraft.client.gui.screens.packs.PackSelectionScreen;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.network.chat.Component;
import net.minecraft.resources.Identifier;
import net.minecraft.server.packs.repository.PackCompatibility;
import net.minecraft.server.packs.repository.PackRepository;
import org.jspecify.annotations.Nullable;

/** Which resource packs are on, and in what order. The game's own model decides what may move where. */
public final class PacksScreen extends PanelScreen {
	private static final float CARD = 86;
	private static final float STEP = CARD + 8;
	private static final float FOOTER = 78;
	private static final int LOOK_EVERY = 40;

	private final PackRepository repository = minecraft.getResourcePackRepository();
	private final Path folder = minecraft.getResourcePackDirectory();
	private final PackSelectionModel model;
	private final PackIcons icons = new PackIcons();
	private final Scroller availableScroll = new Scroller("available");
	private final Scroller selectedScroll = new Scroller("selected");
	private final List<String> before;
	private List<PackSelectionModel.Entry> available = List.of();
	private List<PackSelectionModel.Entry> selected = List.of();
	private Map<String, Long> seen;
	private int ticks;

	private PackSelectionModel.@Nullable Entry lifted;
	private float liftedX;
	private float liftedY;
	private float grabX;
	private float grabY;
	private boolean moving;
	private float[] availableAt = new float[4];
	private float[] selectedAt = new float[4];
	private float selectedScrolled;

	public PacksScreen(@Nullable Screen parent) {
		super(Component.translatable("resourcePack.title"), parent, SettingRow.own("packs.search"));
		model = new PackSelectionModel(entry -> { }, pack -> Identifier.withDefaultNamespace("textures/misc/unknown_pack.png"),
			repository, minecraft.options::updateResourcePacks);
		before = selectedIds();
		seen = folderState();
		model.findNewPacks();
		refresh();
	}

	private static String t(String key, Object... values) {
		return I18n.get("luma_client." + key, values);
	}

	private static String plain(Component text) {
		String stripped = ChatFormatting.stripFormatting(text.getString());
		return stripped == null ? "" : stripped.strip();
	}

	private List<String> selectedIds() {
		return model.getSelected().map(PackSelectionModel.Entry::getId).toList();
	}

	/** What the game calls a pack that is a file in the folder. */
	static String idOf(String file) {
		return "file/" + file;
	}

	/** Turns a pack that was just downloaded on. False when it isn't yet, because there is a question to answer here first. */
	boolean turnOn(String file) {
		look();
		model.getUnselected().filter(entry -> entry.getId().equals(idOf(file))).findFirst().ifPresent(entry -> add(entry, -1));
		return selectedIds().contains(idOf(file));
	}

	@Override
	protected void init() {
		super.init();
		if (!folderState().equals(seen)) {
			look();
		}
	}

	private void refresh() {
		String query = search.query();
		available = model.getUnselected().filter(entry -> matches(entry, query)).toList();
		selected = model.getSelected().filter(entry -> matches(entry, query)).toList();
	}

	private static boolean matches(PackSelectionModel.Entry entry, String query) {
		return query.isEmpty() || plain(entry.getTitle()).toLowerCase(Locale.ROOT).contains(query)
			|| plain(entry.getDescription()).toLowerCase(Locale.ROOT).contains(query)
			|| entry.getId().toLowerCase(Locale.ROOT).contains(query);
	}

	@Override
	protected void content(Canvas c, float x, float y, float w, float h) {
		icons.nextFrame();
		refresh();
		c.text(Face.BOLD, 25, title.getString(), x + 28, y + 36, Palette.TEXT);
		c.text(Face.REGULAR, 15, c.fit(Face.REGULAR, 15, I18n.get("pack.dropInfo"), w - 420), x + 28, y + 64, Palette.TEXT_SECONDARY);
		search.draw(ui, x + w - 28 - 320, y + 26, 320, 44);

		float column = (w - 56 - 28) / 2;
		float top = y + 126;
		float room = h - 126 - FOOTER;
		float right = x + 28 + column + 28;
		columnTitle(c, I18n.get("pack.available.title"), "", available.size(), x + 28, y + 104, column);
		columnTitle(c, I18n.get("pack.selected.title"), t("packs.order"), selected.size(), right, y + 104, column);
		availableAt = new float[] {x + 28, top, column, room};
		selectedAt = new float[] {right, top, column, room};
		moving = lifted != null && (moving || Math.hypot(ui.mouseX() - liftedX, ui.mouseY() - liftedY) > 7);

		list(c, availableScroll, available, availableAt);
		selectedScrolled = list(c, selectedScroll, selected, selectedAt);
		if (moving) {
			drag(c, column);
		}

		c.fill(x + 1, y + h - FOOTER + 8, w - 2, 1, 0x1AECEAF4);
		float buttonY = y + h - 57;
		ui.button("packs folder", t("packs.folder"), x + 28, buttonY, 200, 44, false, () -> {
			if (Files.isDirectory(folder) || folder.toFile().mkdirs()) {
				Game.openFolder(folder);
			}
		});
		ui.button("download", t("packs.download_title"), x + 240, buttonY, 230, 44, false,
			() -> minecraft.gui.setScreen(new DownloadPacksScreen(this, PackKind.RESOURCE_PACK)));
		if (Neighbours.hasIris() && !(parent instanceof SettingsScreen)) {
			ui.button("shaders", t("options.shaders"), x + 482, buttonY, 180, 44, false, () -> {
				Screen shaders = Neighbours.shaders(this);
				if (shaders != null) {
					minecraft.gui.setScreen(shaders);
				}
			});
		}
		boolean changed = !before.equals(selectedIds());
		ui.button("done", changed ? t("packs.apply") : I18n.get("gui.done"), x + w - 28 - 240, buttonY, 240, 44, true, this::onClose);
	}

	private void columnTitle(Canvas c, String title, String note, int count, float x, float y, float w) {
		String text = title + "  " + count;
		c.text(Face.BOLD, 17, text, x + 2, y, Palette.ACCENT);
		if (!note.isEmpty()) {
			float room = w - c.textWidth(Face.BOLD, 17, text) - 24;
			c.right(Face.REGULAR, 14, c.fit(Face.REGULAR, 14, note, room), x + w - 2, y, Palette.TEXT_MUTED);
		}
	}

	private float list(Canvas c, Scroller scroller, List<PackSelectionModel.Entry> entries, float[] at) {
		float x = at[0];
		float top = at[1];
		float w = at[2];
		float room = at[3];
		c.rounded(x - 8, top - 8, w + 16, room + 12, 16, 0x40100D18);
		float scroll = scroller.draw(ui, x + w + 1, top, room, entries.size() * STEP);
		ui.clip(x - 4, top, w + 4, room, () -> {
			for (int i = 0; i < entries.size(); i++) {
				float y = top + i * STEP - scroll;
				if (y + CARD > top && y < top + room) {
					PackSelectionModel.Entry entry = entries.get(i);
					boolean gone = moving && lifted != null && lifted.getId().equals(entry.getId());
					c.alpha(gone ? 0.3F : 1);
					card(c, entry, x, y, w - 6, true);
					c.alpha(1);
				}
			}
		});
		if (entries.isEmpty()) {
			c.icon(Icon.LAYERS, x + w / 2, top + 90, 42, Palette.TEXT_MUTED);
			c.centered(Face.REGULAR, 16, c.fit(Face.REGULAR, 16, t(search.isEmpty() ? "packs.none" : "options.nothing"), w - 30),
				x + w / 2, top + 134, Palette.TEXT_SECONDARY);
		}
		return scroll;
	}

	private void card(Canvas c, PackSelectionModel.Entry entry, float x, float y, float w, boolean live) {
		String name = plain(entry.getTitle());
		boolean on = entry.isSelected();
		boolean canMove = on ? !entry.isFixedPosition() || entry.canUnselect() : entry.canSelect();
		float hover = live && canMove
			? ui.area("pack " + entry.getId(), name, x, y, w, CARD, () -> press(entry, x, y))
			: 0;
		c.rounded(x, y, w, CARD, 14, live ? Palette.mix(0xFF221E2D, 0xFF2D2739, hover) : 0xFF332C42);
		c.image(icons.of(repository.getPack(entry.getId())), x + 11, y + 11, 64, 64, 0, 0, 1, 1, true);

		float actions = live ? actions(entry, name, x + w, y + CARD / 2) : 0;
		float left = x + 88;
		float room = w - 88 - 14 - actions;
		PackCompatibility fits = entry.getCompatibility();
		c.text(Face.MEDIUM, 17, c.fit(Face.MEDIUM, 17, name, room), left, y + 21, Palette.TEXT);
		int lines = fits.isCompatible() ? 2 : 1;
		float at = y + 44;
		for (String line : c.wrap(Face.REGULAR, 14, plain(entry.getExtendedDescription()), room, lines)) {
			c.text(Face.REGULAR, 14, line, left, at, Palette.TEXT_SECONDARY);
			at += 19;
		}
		if (!fits.isCompatible()) {
			c.icon(Icon.WARNING, left + 8, y + 64, 16, Palette.WARNING);
			c.text(Face.REGULAR, 14, c.fit(Face.REGULAR, 14, plain(fits.getDescription()), room - 24), left + 22, y + 64, Palette.WARNING);
		}
	}

	/** The buttons at the end of a card. Returns how much room they take. */
	private float actions(PackSelectionModel.Entry entry, String name, float right, float middle) {
		String id = entry.getId();
		if (!entry.isSelected()) {
			ui.iconButton("add " + id, Icon.ADD, t("packs.add"), right - 28, middle, 36, 23, true, () -> add(entry, -1));
			return 46;
		}
		float x = right - 28;
		if (entry.canUnselect()) {
			ui.iconButton("remove " + id, Icon.REMOVE, t("packs.remove"), x, middle, 36, 23, true, entry::unselect);
		} else {
			ui.c.icon(Icon.LOCK, x, middle, 18, Palette.TEXT_MUTED);
		}
		boolean up = entry.canMoveUp();
		boolean down = entry.canMoveDown();
		if (!search.query().isEmpty() || entry.isFixedPosition() || !up && !down) {
			return 46;
		}
		x -= 38;
		if (up) {
			ui.iconButton("up " + id, Icon.UP, t("packs.up"), x, middle - 17, 32, 22, false, entry::moveUp);
		}
		if (down) {
			ui.iconButton("down " + id, Icon.DOWN, t("packs.down"), x, middle + 17, 32, 22, true, entry::moveDown);
		}
		return 84;
	}

	/** Picks a card up with the mouse; with the keyboard it goes straight to the other side. */
	private void press(PackSelectionModel.Entry entry, float x, float y) {
		if (!ui.byMouse()) {
			if (!entry.isSelected()) {
				add(entry, -1);
			} else if (entry.canUnselect()) {
				entry.unselect();
			}
			return;
		}
		lifted = entry;
		moving = false;
		liftedX = ui.mouseX();
		liftedY = ui.mouseY();
		grabX = ui.mouseX() - x;
		grabY = ui.mouseY() - y;
		ui.hold("pack " + entry.getId(), this::drop);
	}

	private boolean overSelected() {
		return ui.mouseX() >= selectedAt[0] - 14;
	}

	private int slot() {
		return Math.clamp(Math.round((ui.mouseY() - selectedAt[1] + selectedScrolled) / STEP), 0, selected.size());
	}

	private void drag(Canvas c, float column) {
		PackSelectionModel.Entry entry = lifted;
		if (entry == null) {
			return;
		}
		if (overSelected()) {
			float edge = ui.mouseY() - selectedAt[1];
			if (edge < 40) {
				selectedScroll.by(-500 * ui.seconds());
			} else if (edge > selectedAt[3] - 40) {
				selectedScroll.by(500 * ui.seconds());
			}
			if (!entry.isFixedPosition()) {
				float y = selectedAt[1] + slot() * STEP - selectedScrolled - 5.5F;
				ui.clip(selectedAt[0] - 4, selectedAt[1] - 8, selectedAt[2] + 4, selectedAt[3] + 12,
					() -> c.rounded(selectedAt[0], y, selectedAt[2] - 6, 3, 1.5F, Palette.ACCENT));
			}
		} else if (entry.isSelected() && entry.canUnselect()) {
			c.outline(availableAt[0] - 8, availableAt[1] - 8, availableAt[2] + 16, availableAt[3] + 12, 16, 2, Palette.ACCENT);
		}
		float x = ui.mouseX() - grabX;
		float y = ui.mouseY() - grabY;
		card(c, entry, x, y, column - 6, false);
		c.outline(x, y, column - 6, CARD, 14, 1.5F, Palette.ACCENT);
	}

	private void drop() {
		PackSelectionModel.Entry entry = lifted;
		boolean moved = moving;
		lifted = null;
		moving = false;
		if (entry == null) {
			return;
		}
		if (!moved) {
			if (!entry.isSelected()) {
				add(entry, -1);
			}
		} else if (overSelected()) {
			int target = realSlot(slot());
			if (entry.isSelected()) {
				int from = selectedIds().indexOf(entry.getId());
				place(entry.getId(), target > from ? target - 1 : target);
			} else {
				add(entry, target);
			}
		} else if (entry.isSelected() && entry.canUnselect()) {
			entry.unselect();
		}
	}

	/** A place in the list as it is shown, which a search makes shorter, as a place among all selected packs. */
	private int realSlot(int shown) {
		List<String> all = selectedIds();
		if (shown < selected.size()) {
			return all.indexOf(selected.get(shown).getId());
		}
		return selected.isEmpty() ? all.size() : all.indexOf(selected.getLast().getId()) + 1;
	}

	/** Moves a selected pack one step at a time, as far as the game lets it. */
	private void place(String id, int target) {
		PackSelectionModel.Entry entry = model.getSelected().filter(each -> each.getId().equals(id)).findFirst().orElse(null);
		if (entry == null || entry.isFixedPosition()) {
			return;
		}
		int at = selectedIds().indexOf(id);
		while (at < target && entry.canMoveDown()) {
			entry.moveDown();
			at++;
		}
		while (at > target && entry.canMoveUp()) {
			entry.moveUp();
			at--;
		}
	}

	private void add(PackSelectionModel.Entry entry, int target) {
		Runnable select = () -> {
			entry.select();
			if (target >= 0) {
				place(entry.getId(), target);
			}
		};
		if (entry.getCompatibility().isCompatible()) {
			select.run();
		} else {
			ask(I18n.get("pack.incompatible.confirm.title"), plain(entry.getCompatibility().getConfirmation()), t("packs.add"), select, () -> { });
		}
	}

	@Override
	public void onFilesDrop(List<Path> files) {
		String names = files.stream().map(PacksScreen::name).collect(Collectors.joining("\n"));
		ask(I18n.get("pack.dropConfirm"), names, t("packs.add"), () -> {
			List<Path> packs = new ArrayList<>();
			List<Path> others = new ArrayList<>();
			for (Path file : files) {
				(Game.isPack(file) ? packs : others).add(file);
			}
			if (!packs.isEmpty()) {
				PackSelectionScreen.copyPacks(minecraft, packs, folder);
				look();
			}
			if (!others.isEmpty()) {
				ask(I18n.get("pack.dropRejected.title"),
					I18n.get("pack.dropRejected.message", others.stream().map(PacksScreen::name).collect(Collectors.joining("\n"))),
					I18n.get("gui.ok"), () -> { }, null);
			}
		}, () -> { });
	}

	private static String name(Path file) {
		return String.valueOf(file.getFileName());
	}

	/** Reads the folder again. The cards keep their places. */
	private void look() {
		seen = folderState();
		model.findNewPacks();
		icons.close();
	}

	private Map<String, Long> folderState() {
		Map<String, Long> state = new TreeMap<>();
		if (Files.isDirectory(folder)) {
			try (Stream<Path> files = Files.list(folder)) {
				files.forEach(file -> state.put(name(file), file.toFile().lastModified()));
			} catch (IOException | java.io.UncheckedIOException e) {
				LumaClient.LOGGER.debug("Could not look in {}", folder, e);
			}
		}
		return state;
	}

	@Override
	public void tick() {
		if (++ticks % LOOK_EVERY == 0 && lifted == null && !folderState().equals(seen)) {
			look();
		}
	}

	@Override
	protected void scrolled(float amount) {
		(overSelected() ? selectedScroll : availableScroll).by(amount);
	}

	/** Loads the packs again when something changed; the game shows its own loading screen for that. */
	@Override
	public void onClose() {
		ui.release();
		model.commit();
		minecraft.gui.setScreen(parent);
	}

	@Override
	public void removed() {
		super.removed();
		icons.close();
	}

	/** The ids of the packs that are on, the strongest first; for the client's own checks. */
	public List<String> chosen() {
		return selectedIds();
	}
}
