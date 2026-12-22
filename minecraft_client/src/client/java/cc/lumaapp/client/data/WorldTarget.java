package cc.lumaapp.client.data;

import cc.lumaapp.client.LumaClient;
import com.mojang.blaze3d.platform.NativeImage;
import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.LinkOption;
import java.nio.file.Path;
import java.time.Instant;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.time.format.FormatStyle;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.screens.FaviconTexture;
import net.minecraft.client.gui.screens.NoticeWithLinkScreen;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.resources.Identifier;
import net.minecraft.world.level.storage.LevelSummary;

public final class WorldTarget implements PlayTarget {
	private final LevelSummary summary;
	private final FaviconTexture icon;
	private final String detail;

	public WorldTarget(LevelSummary summary) {
		this.summary = summary;
		this.icon = FaviconTexture.forWorld(Minecraft.getInstance().getTextureManager(), summary.getLevelId());
		String played = summary.getLastPlayed() <= 0 ? "" : DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)
			.format(Instant.ofEpochMilli(summary.getLastPlayed()).atZone(ZoneId.systemDefault()));
		String mode = summary.isHardcore()
			? net.minecraft.client.resources.language.I18n.get("gameMode.hardcore")
			: summary.getGameMode().getShortDisplayName().getString();
		this.detail = played.isEmpty() ? mode : mode + " · " + played;
		loadIcon();
	}

	private void loadIcon() {
		Path file = summary.getIcon();
		if (file == null || !Files.isRegularFile(file, LinkOption.NOFOLLOW_LINKS)) {
			return;
		}
		try (InputStream in = Files.newInputStream(file)) {
			icon.upload(NativeImage.read(in));
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.warn("Could not read the icon of world {}", summary.getLevelId(), e);
		}
	}

	@Override
	public String name() {
		return summary.getLevelName();
	}

	@Override
	public Identifier icon() {
		return icon.textureLocation();
	}

	@Override
	public String detail() {
		return detail;
	}

	@Override
	public int dot() {
		return 0;
	}

	@Override
	public void play(Screen parent) {
		Minecraft minecraft = Minecraft.getInstance();
		Runnable back = () -> minecraft.gui.setScreen(parent);
		if (summary instanceof LevelSummary.SymlinkLevelSummary) {
			minecraft.gui.setScreen(NoticeWithLinkScreen.createWorldSymlinkWarningScreen(back));
		} else if (summary.primaryActionActive()) {
			minecraft.createWorldOpenFlows().openWorld(summary.getLevelId(), back);
		} else {
			minecraft.gui.setScreen(new net.minecraft.client.gui.screens.worldselection.SelectWorldScreen(parent));
		}
	}

	@Override
	public void close() {
		if (!icon.isClosed()) {
			icon.close();
		}
	}
}
