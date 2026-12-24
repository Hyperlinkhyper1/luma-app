package cc.lumaapp.client.packs;

import cc.lumaapp.client.LumaClient;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HashMap;
import java.util.HexFormat;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.Semaphore;
import java.util.stream.Stream;
import org.jspecify.annotations.Nullable;

/**
 * The packs that are being downloaded and the ones that are there already. A download goes on when its
 * screen closes. A file only gets its real name once it is complete and its hash is right, so the game
 * never sees half a pack.
 */
public final class Downloads {
	private static final Semaphore AT_ONCE = new Semaphore(3);
	private static final Map<String, Download> RUNNING = new ConcurrentHashMap<>();
	private static final Map<PackKind, Map<String, Path>> INSTALLED = new ConcurrentHashMap<>();
	private static final Map<String, String> HASHES = new ConcurrentHashMap<>();

	/** One download, from the click until the file is there. */
	public static final class Download {
		private volatile float progress;
		private volatile boolean cancelled;
		private volatile boolean failed;
		private volatile @Nullable InputStream from;

		public float progress() {
			return progress;
		}

		public boolean failed() {
			return failed;
		}
	}

	private Downloads() {
	}

	/** The download of a project that runs or went wrong, or null. */
	public static @Nullable Download of(String project) {
		return RUNNING.get(project);
	}

	/** The name of the file a project is in, or null while it isn't there. */
	public static @Nullable String installed(PackKind kind, String project) {
		Path file = INSTALLED.getOrDefault(kind, Map.of()).get(project);
		return file == null ? null : file.getFileName().toString();
	}

	public static void start(PackKind kind, String project) {
		Download running = RUNNING.get(project);
		if (running != null && !running.failed) {
			return;
		}
		Download download = new Download();
		RUNNING.put(project, download);
		Path folder = kind.folder();
		Thread.ofVirtual().name("luma pack download").start(() -> {
			try {
				AT_ONCE.acquire();
				try {
					Path file = fetch(download, kind, project, folder);
					INSTALLED.computeIfAbsent(kind, each -> new ConcurrentHashMap<>()).put(project, file);
				} finally {
					AT_ONCE.release();
				}
				RUNNING.remove(project, download);
			} catch (IOException | InterruptedException | RuntimeException e) {
				if (download.cancelled) {
					return;
				}
				LumaClient.LOGGER.warn("Could not download {}", project, e);
				download.failed = true;
			}
		});
	}

	public static void cancel(String project) {
		Download download = RUNNING.remove(project);
		if (download == null) {
			return;
		}
		download.cancelled = true;
		InputStream from = download.from;
		if (from != null) {
			Thread.ofVirtual().start(() -> {
				try {
					from.close();
				} catch (IOException e) {
					LumaClient.LOGGER.debug("Could not stop the download of {}", project, e);
				}
			});
		}
	}

	private static Path fetch(Download download, PackKind kind, String project, Path folder) throws IOException, InterruptedException {
		stopIfCancelled(download);
		Modrinth.PackFile file = Modrinth.newest(kind, project);
		Files.createDirectories(folder);
		Path part = Files.createTempFile(folder, ".luma-", ".part");
		try {
			MessageDigest digest = digest("SHA-512");
			try (InputStream in = Modrinth.open(file); OutputStream out = Files.newOutputStream(part)) {
				download.from = in;
				byte[] buffer = new byte[1 << 16];
				long done = 0;
				for (int read = in.read(buffer); read >= 0; read = in.read(buffer)) {
					stopIfCancelled(download);
					done += read;
					if (done > file.size()) {
						throw new IOException(file.name() + " is larger than Modrinth says");
					}
					digest.update(buffer, 0, read);
					out.write(buffer, 0, read);
					download.progress = (float) done / file.size();
				}
			}
			stopIfCancelled(download);
			if (!HexFormat.of().formatHex(digest.digest()).equalsIgnoreCase(file.sha512())) {
				throw new IOException(file.name() + " is not the file Modrinth describes");
			}
			return putInPlace(part, folder, file);
		} finally {
			Files.deleteIfExists(part);
		}
	}

	private static void stopIfCancelled(Download download) throws IOException {
		if (download.cancelled) {
			throw new IOException("Cancelled");
		}
	}

	/** Never replaces a file: one with the same name but something else in it is the player's own. */
	private static synchronized Path putInPlace(Path part, Path folder, Modrinth.PackFile file) throws IOException {
		String stem = file.name().substring(0, file.name().length() - 4);
		Path target = folder.resolve(file.name());
		for (int i = 2; Files.exists(target); i++) {
			if (Files.isRegularFile(target) && Files.mismatch(part, target) == -1) {
				return target;
			}
			target = folder.resolve(stem + " (" + i + ").zip");
		}
		return Files.move(part, target);
	}

	/** Finds out which projects are in the folder already, whoever put them there. */
	public static void look(PackKind kind) {
		Path folder = kind.folder();
		Thread.ofVirtual().name("luma pack folder").start(() -> {
			try {
				Map<String, Path> byHash = new HashMap<>();
				for (Path file : zips(folder)) {
					byHash.put(hash(file), file);
				}
				Map<String, Path> found = new ConcurrentHashMap<>();
				if (!byHash.isEmpty()) {
					Modrinth.projectsOf(byHash.keySet()).forEach((hash, project) -> {
						Path file = byHash.get(hash);
						if (file != null) {
							found.put(project, file);
						}
					});
				}
				INSTALLED.merge(kind, found, (before, now) -> {
					before.forEach((project, file) -> {
						if (Files.exists(file)) {
							now.putIfAbsent(project, file);
						}
					});
					return now;
				});
			} catch (IOException | InterruptedException | RuntimeException e) {
				LumaClient.LOGGER.debug("Could not tell which packs are in {}", folder, e);
			}
		});
	}

	private static List<Path> zips(Path folder) throws IOException {
		if (!Files.isDirectory(folder)) {
			return List.of();
		}
		try (Stream<Path> files = Files.list(folder)) {
			return files.filter(file -> Modrinth.isFileName(file.getFileName().toString()) && Files.isRegularFile(file)).toList();
		}
	}

	private static String hash(Path file) throws IOException {
		String key = file + "|" + Files.size(file) + "|" + Files.getLastModifiedTime(file).toMillis();
		String known = HASHES.get(key);
		if (known != null) {
			return known;
		}
		MessageDigest digest = digest("SHA-1");
		try (InputStream in = Files.newInputStream(file)) {
			byte[] buffer = new byte[1 << 16];
			for (int read = in.read(buffer); read >= 0; read = in.read(buffer)) {
				digest.update(buffer, 0, read);
			}
		}
		String hash = HexFormat.of().formatHex(digest.digest());
		HASHES.put(key, hash);
		return hash;
	}

	private static MessageDigest digest(String name) {
		try {
			return MessageDigest.getInstance(name);
		} catch (NoSuchAlgorithmException e) {
			throw new IllegalStateException(e);
		}
	}
}
