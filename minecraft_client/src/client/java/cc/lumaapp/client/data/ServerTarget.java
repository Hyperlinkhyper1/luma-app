package cc.lumaapp.client.data;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.ui.Palette;
import com.mojang.blaze3d.platform.NativeImage;
import java.io.IOException;
import java.net.UnknownHostException;
import net.minecraft.SharedConstants;
import net.minecraft.client.Minecraft;
import net.minecraft.client.gui.screens.ConnectScreen;
import net.minecraft.client.gui.screens.FaviconTexture;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.gui.screens.multiplayer.SafetyScreen;
import net.minecraft.client.multiplayer.ServerData;
import net.minecraft.client.multiplayer.ServerStatusPinger;
import net.minecraft.client.multiplayer.resolver.ServerAddress;
import net.minecraft.client.resources.language.I18n;
import net.minecraft.resources.Identifier;
import net.minecraft.server.network.EventLoopGroupHolder;
import net.minecraft.util.Util;

public final class ServerTarget implements PlayTarget {
	private enum Status {
		WAITING,
		ONLINE,
		OTHER_VERSION,
		OFFLINE
	}

	private final ServerData data;
	private final FaviconTexture icon;
	private volatile Status status = Status.WAITING;
	private boolean asked;
	private long askedAt;

	public ServerTarget(ServerData data) {
		this.data = data;
		this.icon = FaviconTexture.forServer(Minecraft.getInstance().getTextureManager(), data.ip);
		loadIcon();
	}

	private void loadIcon() {
		byte[] bytes = data.getIconBytes();
		if (bytes == null || icon.isClosed()) {
			return;
		}
		try {
			icon.upload(NativeImage.read(bytes));
		} catch (IOException | RuntimeException e) {
			LumaClient.LOGGER.warn("Could not read the icon of server {}", data.ip, e);
		}
	}

	/** Asks the server how it is doing, once. */
	public void ping(ServerStatusPinger pinger) {
		if (asked) {
			if (status == Status.WAITING && Util.getMillis() - askedAt > 15_000) {
				status = Status.OFFLINE;
			}
			return;
		}
		asked = true;
		askedAt = Util.getMillis();
		Minecraft minecraft = Minecraft.getInstance();
		boolean nativeTransport = minecraft.options.useNativeTransport();
		Thread.ofVirtual().name("luma server ping").start(() -> {
			try {
				pinger.pingServer(data, () -> minecraft.execute(this::loadIcon), () -> status =
					data.protocol == SharedConstants.getCurrentVersion().protocolVersion() ? Status.ONLINE : Status.OTHER_VERSION,
					EventLoopGroupHolder.remote(nativeTransport));
			} catch (UnknownHostException | RuntimeException e) {
				status = Status.OFFLINE;
			}
		});
	}

	@Override
	public String name() {
		return data.name;
	}

	@Override
	public Identifier icon() {
		return icon.textureLocation();
	}

	@Override
	public String detail() {
		return switch (status) {
			case WAITING -> I18n.get("luma_client.play.pinging");
			case OFFLINE -> I18n.get("luma_client.play.offline");
			case OTHER_VERSION -> I18n.get("luma_client.play.other_version", data.version.getString());
			case ONLINE -> I18n.get("luma_client.play.online", data.players == null ? 0 : data.players.online(), data.ping);
		};
	}

	@Override
	public int dot() {
		return switch (status) {
			case WAITING -> Palette.TEXT_MUTED;
			case OFFLINE -> Palette.DANGER;
			case OTHER_VERSION -> Palette.WARNING;
			case ONLINE -> Palette.SUCCESS;
		};
	}

	@Override
	public void play(Screen parent) {
		Minecraft minecraft = Minecraft.getInstance();
		if (!minecraft.options.skipMultiplayerWarning) {
			minecraft.gui.setScreen(new SafetyScreen(parent));
			return;
		}
		ConnectScreen.startConnecting(parent, minecraft, ServerAddress.parseString(data.ip), data, false, null);
	}

	@Override
	public void close() {
		if (!icon.isClosed()) {
			icon.close();
		}
	}
}
