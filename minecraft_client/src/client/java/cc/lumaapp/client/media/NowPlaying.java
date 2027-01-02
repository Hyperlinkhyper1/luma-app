package cc.lumaapp.client.media;

import cc.lumaapp.client.LumaClient;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.TimeUnit;
import org.jspecify.annotations.Nullable;

/** Keeps the current song up to date while something on screen shows it. Windows only. */
public final class NowPlaying {
	private static final boolean WINDOWS = System.getProperty("os.name", "").startsWith("Windows");
	/** How long the song is still read after nobody asked for it. */
	private static final long KEPT_NANOS = 3_000_000_000L;
	private static final LinkedBlockingQueue<WindowsMedia.Command> COMMANDS = new LinkedBlockingQueue<>();
	private static volatile @Nullable Track track;
	private static @Nullable Thread worker;
	private static volatile @Nullable Track pretended;
	private static WindowsMedia.@Nullable Command told;
	private static volatile long askedAt;
	private static volatile boolean failed;

	private NowPlaying() {
	}

	/** The song, or null when there is none. Asking for it is what keeps it read. */
	public static @Nullable Track track() {
		ask();
		return pretended != null ? pretended : track;
	}

	private static void ask() {
		askedAt = System.nanoTime();
		if (WINDOWS && !failed && worker == null) {
			worker = Thread.ofPlatform().daemon().name("luma now playing").start(NowPlaying::run);
		}
	}

	private static void send(WindowsMedia.Command command) {
		ask();
		if (pretended != null) {
			told = command;
			return;
		}
		if (WINDOWS && !failed) {
			COMMANDS.add(command);
		}
	}

	public static void toggle() {
		send(WindowsMedia.Command.TOGGLE);
	}

	public static void next() {
		send(WindowsMedia.Command.NEXT);
	}

	public static void previous() {
		send(WindowsMedia.Command.PREVIOUS);
	}

	/** Shows this song in place of the real one, for the client's own checks. */
	static void pretend(@Nullable Track song) {
		pretended = song;
	}

	/** What a button asked of the made-up song; the real one is left alone then. */
	static WindowsMedia.@Nullable Command told() {
		return told;
	}

	private static void run() {
		try (WindowsMedia media = new WindowsMedia()) {
			while (true) {
				WindowsMedia.Command command = COMMANDS.poll(1, TimeUnit.SECONDS);
				if (System.nanoTime() - askedAt > KEPT_NANOS) {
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
