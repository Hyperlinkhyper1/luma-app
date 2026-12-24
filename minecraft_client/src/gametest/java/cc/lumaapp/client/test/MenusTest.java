package cc.lumaapp.client.test;

import cc.lumaapp.client.data.ClientConfig;
import cc.lumaapp.client.mc.Game;
import cc.lumaapp.client.widget.Compact;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.function.Function;
import net.fabricmc.fabric.api.client.gametest.v1.context.ClientGameTestContext;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.components.AbstractSelectionList;
import net.minecraft.client.gui.components.AbstractWidget;
import net.minecraft.client.gui.components.CycleButton;
import net.minecraft.client.gui.components.tabs.MenuTabBar;
import net.minecraft.client.gui.screens.ConfirmScreen;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.gui.screens.TitleScreen;
import net.minecraft.client.gui.screens.multiplayer.JoinMultiplayerScreen;
import net.minecraft.client.gui.screens.worldselection.CreateWorldScreen;
import net.minecraft.client.gui.screens.worldselection.SelectWorldScreen;
import net.minecraft.client.multiplayer.ServerData;
import net.minecraft.client.multiplayer.ServerList;
import net.minecraft.nbt.CompoundTag;
import net.minecraft.nbt.NbtAccounter;
import net.minecraft.nbt.NbtIo;
import net.minecraft.network.chat.Component;
import org.apache.commons.io.FileUtils;

/** The game's own menus in their panel: what they look like, and whether the mouse still finds everything. */
final class MenusTest {
	private MenusTest() {
	}

	static void fromMenu(ClientGameTestContext context) {
		int usual = context.computeOnClient(client -> client.getWindow().getGuiScale());
		createWorld(context);
		worlds(context);
		servers(context);
		show(context, "compact-options", client -> Game.options(new TitleScreen()));
		for (String page : new String[] {"sounds", "video", "language"}) {
			context.clickScreenButton("options." + page);
			context.waitTicks(20);
			context.takeScreenshot("compact-options-" + page);
			context.runOnClient(client -> client.gui.screen().onClose());
			context.waitTicks(5);
		}
		show(context, "compact-question", client -> new ConfirmScreen(yes -> {
		}, Component.translatable("selectWorld.deleteQuestion"), Component.translatable("selectWorld.deleteWarning", "New World")));
		context.setScreen(TitleScreen::new);
		context.waitTicks(5);
		context.runOnClient(client -> {
			if (client.getWindow().getGuiScale() != usual || Compact.left() != 0) {
				throw new AssertionError("The main menu kept the scale of the menu before it");
			}
			ClientConfig.get().compactMenus = false;
			client.gui.setScreen(new SelectWorldScreen(new TitleScreen()));
			if (Compact.shows(client.gui.screen()) || client.gui.screen().width != client.getWindow().getGuiScaledWidth()) {
				throw new AssertionError("The panel is there while it is switched off");
			}
			ClientConfig.get().compactMenus = true;
		});
		context.setScreen(TitleScreen::new);
		context.waitTicks(5);
	}

	/** Without a world the game opens Create New World instead of the list. */
	private static void worlds(ClientGameTestContext context) {
		try (var world = context.worldBuilder().create()) {
			context.waitTicks(5);
		}
		Path saves = context.computeOnClient(client -> client.getLevelSource().getBaseDir());
		List<Path> made = new ArrayList<>();
		try {
			Path first;
			try (var found = Files.list(saves)) {
				first = found.filter(world -> Files.exists(world.resolve("level.dat"))).findFirst().orElseThrow();
			}
			String[] names = {"Survival with friends", "A world with a name that is much too long to fit on one line of its card, whatever the font", "Skyblock", "Redstone", "Castle", "Island"};
			for (int i = 0; i < names.length; i++) {
				Path copy = saves.resolve("luma-test-" + i);
				made.add(copy);
				Files.createDirectories(copy);
				CompoundTag level = NbtIo.readCompressed(first.resolve("level.dat"), NbtAccounter.unlimitedHeap());
				level.getCompoundOrEmpty("Data").putString("LevelName", names[i]);
				NbtIo.writeCompressed(level, copy.resolve("level.dat"));
			}
			show(context, "compact-worlds", client -> new SelectWorldScreen(new TitleScreen()));
			context.runOnClient(client -> {
				if (!(client.gui.screen() instanceof SelectWorldScreen)) {
					throw new AssertionError("The list of worlds did not open, but " + client.gui.screen());
				}
			});
			LumaClientGameTest.click(context, context.computeOnClient(client -> row(client, 1)));
			context.waitTicks(20);
			context.takeScreenshot("compact-worlds-chosen");
			context.runOnClient(client -> {
				if (list(client).getSelected() != list(client).children().get(1)) {
					throw new AssertionError("A click on the second world did not choose it");
				}
			});
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		} finally {
			for (Path copy : made) {
				try {
					FileUtils.deleteDirectory(copy.toFile());
				} catch (IOException e) {
					throw new UncheckedIOException(e);
				}
			}
		}
	}

	private static void servers(ClientGameTestContext context) {
		ServerData server = new ServerData("A server of friends", "127.0.0.1:1", ServerData.Type.OTHER);
		context.runOnClient(client -> {
			ServerList servers = new ServerList(client);
			servers.load();
			servers.add(server, false);
			servers.save();
		});
		show(context, "compact-servers", client -> new JoinMultiplayerScreen(new TitleScreen()));
		context.runOnClient(client -> {
			ServerList servers = new ServerList(client);
			servers.load();
			servers.remove(servers.get(servers.size() - 1));
			servers.save();
		});
	}

	private static AbstractSelectionList<?> list(Minecraft client) {
		return (AbstractSelectionList<?>) client.gui.screen().children().stream().filter(AbstractSelectionList.class::isInstance).findFirst().orElseThrow();
	}

	/** The middle of a row, in window pixels. */
	private static float[] row(Minecraft client, int index) {
		AbstractSelectionList<?> list = list(client);
		int scale = client.getWindow().getGuiScale();
		return new float[] {
			(Compact.left() + list.getX() + list.getWidth() / 2.0F) * scale,
			(Compact.top() + (list.getRowTop(index) + list.getRowBottom(index)) / 2.0F) * scale
		};
	}

	private static void createWorld(ClientGameTestContext context) {
		context.runOnClient(client -> CreateWorldScreen.openFresh(client, () -> {
		}));
		context.waitForScreen(CreateWorldScreen.class);
		context.waitTicks(20);
		expectPanel(context);
		context.takeScreenshot("compact-create-world");
		String before = context.computeOnClient(client -> firstChoice(client).getValue().toString());
		LumaClientGameTest.click(context, context.computeOnClient(client -> middle(client, firstChoice(client))));
		context.waitTicks(20);
		String after = context.computeOnClient(client -> firstChoice(client).getValue().toString());
		if (before.equals(after)) {
			throw new AssertionError("A click on the game mode did not reach it");
		}
		context.takeScreenshot("compact-create-world-pointed");
		for (int i = 1; i <= 2; i++) {
			int tab = i;
			LumaClientGameTest.click(context, context.computeOnClient(client -> middle(client, tabButton(client, tab))));
			context.waitTicks(20);
			context.takeScreenshot("compact-create-world-" + (i + 1));
		}
		context.runOnClient(Minecraft::resizeGui);
		context.waitTicks(2);
		expectPanel(context);
	}

	private static void show(ClientGameTestContext context, String name, Function<Minecraft, Screen> screen) {
		context.runOnClient(client -> client.gui.setScreen(screen.apply(client)));
		context.waitTicks(40);
		expectPanel(context);
		context.takeScreenshot(name);
	}

	/** Nothing on the screen may stick out of its panel. */
	private static void expectPanel(ClientGameTestContext context) {
		context.runOnClient(client -> {
			Screen screen = client.gui.screen();
			if (!Compact.shows(screen)) {
				throw new AssertionError(screen + " is not in a panel");
			}
			for (var child : screen.children()) {
				if (child instanceof AbstractWidget widget && (widget.getX() < 0 || widget.getY() < 0
					|| widget.getRight() > screen.width || widget.getBottom() > screen.height)) {
					throw new AssertionError(widget.getMessage().getString() + " sticks out of " + screen);
				}
			}
		});
	}

	private static CycleButton<?> firstChoice(Minecraft client) {
		return (CycleButton<?>) client.gui.screen().children().stream().filter(CycleButton.class::isInstance).findFirst().orElseThrow();
	}

	private static MenuTabBar tabs(Minecraft client) {
		return (MenuTabBar) client.gui.screen().children().stream().filter(MenuTabBar.class::isInstance).findFirst().orElseThrow();
	}

	private static AbstractWidget tabButton(Minecraft client, int index) {
		return (AbstractWidget) tabs(client).children().get(index);
	}

	/** In window pixels. */
	private static float[] middle(Minecraft client, AbstractWidget widget) {
		int scale = client.getWindow().getGuiScale();
		return new float[] {
			(Compact.left() + widget.getX() + widget.getWidth() / 2.0F) * scale,
			(Compact.top() + widget.getY() + widget.getHeight() / 2.0F) * scale
		};
	}
}
