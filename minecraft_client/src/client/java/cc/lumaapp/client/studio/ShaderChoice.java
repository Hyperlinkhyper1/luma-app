package cc.lumaapp.client.studio;

import cc.lumaapp.client.LumaClient;
import cc.lumaapp.client.packs.PackKind;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Optional;
import java.util.stream.Stream;
import net.fabricmc.loader.api.FabricLoader;
import org.jspecify.annotations.Nullable;

/** The shader packs of Iris, and which one it uses. An empty name means none. */
public final class ShaderChoice {
	private static final String IRIS = "net.irisshaders.iris.Iris";

	/** What the player used outside the studio. */
	record Before(String pack, boolean on) {
		void restore() {
			if (!equals(remember())) {
				use(pack, on);
			}
		}
	}

	private ShaderChoice() {
	}

	public static boolean available() {
		return FabricLoader.getInstance().isModLoaded("iris");
	}

	public static List<String> all() {
		List<String> found = new ArrayList<>();
		Path folder = PackKind.SHADER.folder();
		if (Files.isDirectory(folder)) {
			try (Stream<Path> files = Files.list(folder)) {
				files.filter(file -> Files.isDirectory(file) ? Files.isDirectory(file.resolve("shaders"))
					: String.valueOf(file.getFileName()).toLowerCase(Locale.ROOT).endsWith(".zip"))
					.forEach(file -> found.add(String.valueOf(file.getFileName())));
			} catch (IOException | UncheckedIOException e) {
				LumaClient.LOGGER.warn("Could not look for shader packs", e);
			}
		}
		found.sort(String.CASE_INSENSITIVE_ORDER);
		return found;
	}

	static @Nullable Before remember() {
		if (!available()) {
			return null;
		}
		try {
			Object config = config();
			Optional<?> name = (Optional<?>) config.getClass().getMethod("getShaderPackName").invoke(config);
			boolean on = (boolean) config.getClass().getMethod("areShadersEnabled").invoke(config);
			return new Before(name.map(String::valueOf).orElse(""), on);
		} catch (ReflectiveOperationException | RuntimeException | LinkageError e) {
			LumaClient.LOGGER.warn("Could not ask Iris for its shader pack", e);
			return null;
		}
	}

	/** The pack that is on now. */
	public static String current() {
		Before now = remember();
		return now == null || !now.on ? "" : now.pack;
	}

	/** False when the pack doesn't work. Takes as long as the pack takes to compile. */
	public static boolean use(String pack) {
		return use(pack, !pack.isEmpty());
	}

	private static boolean use(String pack, boolean on) {
		try {
			Object config = config();
			Class<?> type = config.getClass();
			if (!pack.isEmpty()) {
				type.getMethod("setShaderPackName", String.class).invoke(config, pack);
			}
			type.getMethod("setShadersEnabled", boolean.class).invoke(config, on);
			type.getMethod("save").invoke(config);
			Class<?> iris = Class.forName(IRIS);
			iris.getMethod("reload").invoke(null);
			return !on || !(boolean) iris.getMethod("isFallback").invoke(null);
		} catch (ReflectiveOperationException | RuntimeException | LinkageError e) {
			LumaClient.LOGGER.warn("Could not switch to the shader pack {}", pack, e);
			return false;
		}
	}

	private static Object config() throws ReflectiveOperationException {
		return Class.forName(IRIS).getMethod("getIrisConfig").invoke(null);
	}
}
