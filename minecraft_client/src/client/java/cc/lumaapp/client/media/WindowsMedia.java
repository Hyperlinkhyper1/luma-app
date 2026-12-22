package cc.lumaapp.client.media;

import static java.lang.foreign.ValueLayout.ADDRESS;
import static java.lang.foreign.ValueLayout.JAVA_BYTE;
import static java.lang.foreign.ValueLayout.JAVA_CHAR;
import static java.lang.foreign.ValueLayout.JAVA_INT;
import static java.lang.foreign.ValueLayout.JAVA_LONG;

import java.io.ByteArrayOutputStream;
import java.lang.foreign.Arena;
import java.lang.foreign.FunctionDescriptor;
import java.lang.foreign.Linker;
import java.lang.foreign.MemoryLayout;
import java.lang.foreign.MemorySegment;
import java.lang.foreign.SymbolLookup;
import java.lang.invoke.MethodHandle;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.UUID;

/**
 * Reads the song Windows shows on its own volume flyout, whichever app plays
 * it. That is the system's media session manager, called through its COM
 * interfaces: a method is a slot number in an object's table, counted in the
 * order windows.media.control.h lists them, after the six every WinRT object
 * starts with. Everything here runs on the one thread that made it.
 */
final class WindowsMedia implements AutoCloseable {
	private static final int QUERY_INTERFACE = 0;
	private static final int RELEASE = 2;
	private static final int STREAM_READ = 3;
	private static final int ASYNC_STATUS = 7;
	private static final int ASYNC_RESULTS = 8;
	private static final int FIRST = 6;
	private static final int TICKS_PER_MS = 10_000;
	private static final long EPOCH_DIFFERENCE_MS = 11_644_473_600_000L;
	private static final int LARGEST_ARTWORK = 4 << 20;
	private static final int PLAYING = 4;
	private static final int PAUSED = 5;

	private static final String MANAGER = "Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager";
	private static final UUID MANAGER_STATICS = UUID.fromString("2050c4ee-11a0-57de-aed7-c97c70338245");
	private static final UUID ASYNC_INFO = UUID.fromString("00000036-0000-0000-c000-000000000046");
	private static final UUID STREAM = UUID.fromString("0000000c-0000-0000-c000-000000000046");

	enum Command {
		TOGGLE(20),
		NEXT(16),
		PREVIOUS(17);

		private final int slot;

		Command(int slot) {
			this.slot = slot;
		}
	}

	private final Arena arena = Arena.ofConfined();
	private final Linker linker = Linker.nativeLinker();
	private final MethodHandle get;
	private final MethodHandle query;
	private final MethodHandle release;
	private final MethodHandle read;
	private final MethodHandle createString;
	private final MethodHandle deleteString;
	private final MethodHandle stringBuffer;
	private final MethodHandle streamOver;
	private MemorySegment manager = MemorySegment.NULL;

	private String artworkOf = "";
	private byte[] artwork = {};
	private int artworkTries;

	WindowsMedia() throws Throwable {
		SymbolLookup combase = SymbolLookup.libraryLookup("combase.dll", arena);
		SymbolLookup shcore = SymbolLookup.libraryLookup("shcore.dll", arena);
		get = linker.downcallHandle(FunctionDescriptor.of(JAVA_INT, ADDRESS, ADDRESS));
		query = linker.downcallHandle(FunctionDescriptor.of(JAVA_INT, ADDRESS, ADDRESS, ADDRESS));
		release = linker.downcallHandle(FunctionDescriptor.of(JAVA_INT, ADDRESS));
		read = linker.downcallHandle(FunctionDescriptor.of(JAVA_INT, ADDRESS, ADDRESS, JAVA_INT, ADDRESS));
		createString = function(combase, "WindowsCreateString", FunctionDescriptor.of(JAVA_INT, ADDRESS, JAVA_INT, ADDRESS));
		deleteString = function(combase, "WindowsDeleteString", FunctionDescriptor.of(JAVA_INT, ADDRESS));
		stringBuffer = function(combase, "WindowsGetStringRawBuffer", FunctionDescriptor.of(ADDRESS, ADDRESS, ADDRESS));
		streamOver = function(shcore, "CreateStreamOverRandomAccessStream",
			FunctionDescriptor.of(JAVA_INT, ADDRESS, ADDRESS, ADDRESS));
		MethodHandle initialize = function(combase, "RoInitialize", FunctionDescriptor.of(JAVA_INT, JAVA_INT));
		MethodHandle factory = function(combase, "RoGetActivationFactory",
			FunctionDescriptor.of(JAVA_INT, ADDRESS, ADDRESS, ADDRESS));
		int multithreaded = 1;
		check((int) initialize.invokeExact(multithreaded));
		try (Arena call = Arena.ofConfined()) {
			MemorySegment out = call.allocate(ADDRESS);
			MemorySegment name = call.allocate(MANAGER.length() * 2L + 2, 2);
			MemorySegment.copy(MANAGER.toCharArray(), 0, name, JAVA_CHAR, 0, MANAGER.length());
			check((int) createString.invokeExact(name, MANAGER.length(), out));
			MemorySegment className = out.get(ADDRESS, 0);
			check((int) factory.invokeExact(className, guid(call, MANAGER_STATICS), out));
			MemorySegment statics = out.get(ADDRESS, 0);
			int ignored = (int) deleteString.invokeExact(className);
			try {
				manager = finish(object(statics, FIRST));
			} finally {
				release(statics);
			}
		}
	}

	private MethodHandle function(SymbolLookup library, String name, FunctionDescriptor shape) {
		return linker.downcallHandle(library.find(name).orElseThrow(), shape);
	}

	private static void check(int result) {
		if (result < 0) {
			throw new IllegalStateException("Windows said 0x" + Integer.toHexString(result));
		}
	}

	private static MemorySegment guid(Arena arena, UUID id) {
		MemorySegment segment = arena.allocate(16, 8);
		long high = id.getMostSignificantBits();
		segment.set(JAVA_INT, 0, (int) (high >>> 32));
		segment.set(java.lang.foreign.ValueLayout.JAVA_SHORT, 4, (short) (high >>> 16));
		segment.set(java.lang.foreign.ValueLayout.JAVA_SHORT, 6, (short) high);
		segment.set(JAVA_LONG, 8, Long.reverseBytes(id.getLeastSignificantBits()));
		return segment;
	}

	private static MemorySegment method(MemorySegment object, int slot) {
		long pointer = ADDRESS.byteSize();
		MemorySegment table = object.reinterpret(pointer).get(ADDRESS, 0).reinterpret(pointer * (slot + 1));
		return table.get(ADDRESS, pointer * slot);
	}

	/** Calls a method whose only argument is where to put its answer. */
	private MemorySegment call(Arena arena, MemorySegment object, int slot, MemoryLayout answer) throws Throwable {
		MemorySegment out = arena.allocate(answer);
		check((int) get.invokeExact(method(object, slot), object, out));
		return out;
	}

	private MemorySegment object(MemorySegment from, int slot) throws Throwable {
		try (Arena call = Arena.ofConfined()) {
			return call(call, from, slot, ADDRESS).get(ADDRESS, 0);
		}
	}

	private int number(MemorySegment from, int slot) throws Throwable {
		try (Arena call = Arena.ofConfined()) {
			return call(call, from, slot, JAVA_INT).get(JAVA_INT, 0);
		}
	}

	private boolean flag(MemorySegment from, int slot) throws Throwable {
		try (Arena call = Arena.ofConfined()) {
			return call(call, from, slot, JAVA_INT).get(JAVA_BYTE, 0) != 0;
		}
	}

	private long time(MemorySegment from, int slot) throws Throwable {
		try (Arena call = Arena.ofConfined()) {
			return call(call, from, slot, JAVA_LONG).get(JAVA_LONG, 0);
		}
	}

	private String text(MemorySegment from, int slot) throws Throwable {
		MemorySegment string = object(from, slot);
		if (string.address() == 0) {
			return "";
		}
		try (Arena call = Arena.ofConfined()) {
			MemorySegment length = call.allocate(JAVA_INT);
			MemorySegment characters = (MemorySegment) stringBuffer.invokeExact(string, length);
			byte[] bytes = characters.reinterpret(length.get(JAVA_INT, 0) * 2L).toArray(JAVA_BYTE);
			return new String(bytes, StandardCharsets.UTF_16LE);
		} finally {
			int ignored = (int) deleteString.invokeExact(string);
		}
	}

	private void release(MemorySegment object) throws Throwable {
		if (object.address() != 0) {
			int ignored = (int) release.invokeExact(method(object, RELEASE), object);
		}
	}

	private MemorySegment as(MemorySegment object, UUID wanted) throws Throwable {
		try (Arena call = Arena.ofConfined()) {
			MemorySegment out = call.allocate(ADDRESS);
			check((int) query.invokeExact(method(object, QUERY_INTERFACE), object, guid(call, wanted), out));
			return out.get(ADDRESS, 0);
		}
	}

	private void await(MemorySegment operation) throws Throwable {
		MemorySegment info = as(operation, ASYNC_INFO);
		try {
			long until = System.nanoTime() + 3_000_000_000L;
			int status = number(info, ASYNC_STATUS);
			while (status == 0 && System.nanoTime() < until) {
				Thread.sleep(10);
				status = number(info, ASYNC_STATUS);
			}
			if (status != 1) {
				throw new IllegalStateException("Windows did not answer: " + status);
			}
		} finally {
			release(info);
		}
	}

	/** Waits for an operation, lets go of it, and returns the object it made. */
	private MemorySegment finish(MemorySegment operation) throws Throwable {
		try {
			await(operation);
			return object(operation, ASYNC_RESULTS);
		} finally {
			release(operation);
		}
	}

	Track current() throws Throwable {
		MemorySegment session = object(manager, FIRST);
		if (session.address() == 0) {
			return null;
		}
		MemorySegment details = MemorySegment.NULL;
		MemorySegment timeline = MemorySegment.NULL;
		MemorySegment playback = MemorySegment.NULL;
		MemorySegment controls = MemorySegment.NULL;
		try {
			playback = object(session, FIRST + 3);
			int status = number(playback, FIRST + 1);
			if (status != PLAYING && status != PAUSED) {
				return null;
			}
			details = finish(object(session, FIRST + 1));
			String title = text(details, FIRST);
			String artist = text(details, FIRST + 3);
			if (title.isBlank()) {
				return null;
			}
			timeline = object(session, FIRST + 2);
			controls = object(playback, FIRST);
			long start = time(timeline, FIRST);
			long duration = (time(timeline, FIRST + 1) - start) / TICKS_PER_MS;
			long position = (time(timeline, FIRST + 4) - start) / TICKS_PER_MS;
			long updated = time(timeline, FIRST + 5) / TICKS_PER_MS - EPOCH_DIFFERENCE_MS;
			long now = System.currentTimeMillis();
			boolean known = updated > now - 86_400_000L && updated <= now;
			return new Track(title, artist, appName(text(session, FIRST)), status == PLAYING, position, duration,
				known ? updated : now, flag(controls, FIRST + 7), flag(controls, FIRST + 6),
				artwork(details, title + "\n" + artist));
		} finally {
			release(controls);
			release(playback);
			release(timeline);
			release(details);
			release(session);
		}
	}

	/** The cover, read once per song. Apps often set it a moment after the title. */
	private byte[] artwork(MemorySegment details, String song) throws Throwable {
		if (!song.equals(artworkOf)) {
			artworkOf = song;
			artwork = new byte[0];
			artworkTries = 0;
		}
		if (artwork.length == 0 && artworkTries < 5) {
			artworkTries++;
			MemorySegment reference = object(details, FIRST + 9);
			if (reference.address() != 0) {
				try {
					artwork = Covers.small(readAll(finish(object(reference, FIRST))));
				} catch (IllegalStateException e) {
					artwork = new byte[0];
				} finally {
					release(reference);
				}
			}
		}
		return artwork;
	}

	private byte[] readAll(MemorySegment source) throws Throwable {
		MemorySegment stream = MemorySegment.NULL;
		try (Arena call = Arena.ofConfined()) {
			MemorySegment out = call.allocate(ADDRESS);
			check((int) streamOver.invokeExact(source, guid(call, STREAM), out));
			stream = out.get(ADDRESS, 0);
			MemorySegment buffer = call.allocate(64 << 10);
			MemorySegment count = call.allocate(JAVA_INT);
			ByteArrayOutputStream bytes = new ByteArrayOutputStream();
			while (bytes.size() < LARGEST_ARTWORK) {
				check((int) read.invokeExact(method(stream, STREAM_READ), stream, buffer, (int) buffer.byteSize(), count));
				int got = count.get(JAVA_INT, 0);
				if (got <= 0) {
					return bytes.toByteArray();
				}
				bytes.write(buffer.asSlice(0, got).toArray(JAVA_BYTE));
			}
			return new byte[0];
		} finally {
			release(stream);
			release(source);
		}
	}

	void send(Command command) throws Throwable {
		MemorySegment session = object(manager, FIRST);
		if (session.address() == 0) {
			return;
		}
		try {
			MemorySegment operation = object(session, command.slot);
			try {
				await(operation);
			} finally {
				release(operation);
			}
		} finally {
			release(session);
		}
	}

	static String appName(String id) {
		String name = id.contains("!") ? id.substring(id.lastIndexOf('!') + 1) : id;
		name = name.substring(name.lastIndexOf('\\') + 1).replaceFirst("(?i)\\.exe$", "");
		String lower = name.toLowerCase(java.util.Locale.ROOT);
		for (String known : Arrays.asList("Spotify", "Chrome", "Firefox", "Edge", "Brave", "Opera", "VLC", "Deezer", "Tidal", "luma")) {
			if (lower.contains(known.toLowerCase(java.util.Locale.ROOT)) || id.toLowerCase(java.util.Locale.ROOT).contains(known.toLowerCase(java.util.Locale.ROOT))) {
				return known;
			}
		}
		return name.matches("[A-Za-z][A-Za-z ]{1,20}") && !lower.equals("app") ? name : "";
	}

	@Override
	public void close() {
		try {
			release(manager);
		} catch (Throwable e) {
			throw new IllegalStateException(e);
		} finally {
			arena.close();
		}
	}
}
