package cc.lumaapp.client.media;

import cc.lumaapp.client.LumaClient;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.TimeUnit;
import org.jspecify.annotations.Nullable;

/** Keeps the current song up to date while the main menu is open. Windows only. */
public final class NowPlaying {
	private static final LinkedBlockingQueue<WindowsMedia.Command> COMMANDS = new LinkedBlockingQueue<>();
	private static volatile @Nullable Track track;
	private static volatile boolean wanted;
	private static @Nullable Thread worker;
	private static volatile boolean failed;

	private NowPlaying() {
	}

	public static @Nullable Track track() {
		return track;
	}

	public static synchronized void start() {
		wanted = true;
		boolean windows = System.getProperty("os.name", "").startsWith("Windows");
		if (!windows || failed || worker != null && worker.isAlive()) {
			return;
		}
		worker = Thread.ofPlatform().daemon().name("luma now playing").start(NowPlaying::run);
	}

	public static void stop() {
		wanted = false;
	}

	public static void toggle() {
		COMMANDS.add(WindowsMedia.Command.TOGGLE);
	}

	public static void next() {
		COMMANDS.add(WindowsMedia.Command.NEXT);
	}

	public static void previous() {
		COMMANDS.add(WindowsMedia.Command.PREVIOUS);
	}

	private static void run() {
		try (WindowsMedia media = new WindowsMedia()) {
			while (true) {
				WindowsMedia.Command command = COMMANDS.poll(1, TimeUnit.SECONDS);
				if (!wanted) {
					track = null;
					COMMANDS.clear();
					continue;
				}
				try {
					if (command != null) {
						media.send(command);
						Thread.sleep(150);
					}
					track = media.current();
				} catch (IllegalStateException e) {
					track = null;
				}
			}
		} catch (Throwable e) {
			failed = true;
			track = null;
			LumaClient.LOGGER.warn("The song that is playing can't be read on this computer", e);
		}
	}
}
