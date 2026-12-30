package cc.lumaapp.client.studio;

import java.io.ByteArrayOutputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.io.OutputStream;
import java.lang.foreign.MemorySegment;
import java.lang.foreign.ValueLayout;
import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.function.DoubleConsumer;
import java.util.stream.IntStream;
import java.util.zip.Adler32;
import java.util.zip.CRC32;
import java.util.zip.Deflater;

/**
 * Writes a picture of any size without holding it in memory. Strips are packed side by side on a few
 * threads; each ends on a whole byte, so one after the other they are a single stream.
 */
final class PngWriter {
	private static final byte[] SIGNATURE = {(byte) 0x89, 'P', 'N', 'G', '\r', '\n', 0x1A, '\n'};
	private static final int STRIP = 4 << 20;
	private static final int NONE = 0;
	private static final int LEFT = 1;
	private static final int ABOVE = 2;

	private record Strip(byte[] packed, byte[] rows) {
	}

	private PngWriter() {
	}

	/** {@code pixels} holds red, green and blue bytes, row after row from the top. */
	static void write(OutputStream to, MemorySegment pixels, int width, int height, DoubleConsumer progress) throws IOException {
		DataOutputStream out = new DataOutputStream(to);
		out.write(SIGNATURE);
		ByteArrayOutputStream header = new ByteArrayOutputStream();
		DataOutputStream fields = new DataOutputStream(header);
		fields.writeInt(width);
		fields.writeInt(height);
		fields.write(new byte[] {8, 2, 0, 0, 0});
		chunk(out, "IHDR", header.toByteArray());
		chunk(out, "IDAT", new byte[] {0x78, 0x5E});

		int rows = Math.max(1, STRIP / (width * 3));
		int strips = (height + rows - 1) / rows;
		int atOnce = Math.clamp(Runtime.getRuntime().availableProcessors() / 2, 1, 6);
		Adler32 sum = new Adler32();
		for (int first = 0; first < strips; first += atOnce) {
			List<Strip> made = IntStream.range(first, Math.min(strips, first + atOnce)).parallel()
				.mapToObj(i -> strip(pixels, width, i * rows, Math.min(height, (i + 1) * rows), i == strips - 1)).toList();
			for (Strip strip : made) {
				sum.update(strip.rows, 0, strip.rows.length);
				chunk(out, "IDAT", strip.packed);
			}
			progress.accept(Math.min(1, (first + atOnce) / (double) strips));
		}
		int value = (int) sum.getValue();
		chunk(out, "IDAT", new byte[] {(byte) (value >> 24), (byte) (value >> 16), (byte) (value >> 8), (byte) value});
		chunk(out, "IEND", new byte[0]);
		out.flush();
	}

	private static Strip strip(MemorySegment pixels, int width, int from, int to, boolean last) {
		int stride = width * 3;
		byte[] rows = new byte[(stride + 1) * (to - from)];
		byte[] above = new byte[stride];
		byte[] row = new byte[stride];
		if (from > 0) {
			MemorySegment.copy(pixels, ValueLayout.JAVA_BYTE, (from - 1L) * stride, above, 0, stride);
		}
		for (int y = from; y < to; y++) {
			MemorySegment.copy(pixels, ValueLayout.JAVA_BYTE, (long) y * stride, row, 0, stride);
			filter(row, above, rows, (y - from) * (stride + 1));
			byte[] swap = above;
			above = row;
			row = swap;
		}
		Deflater deflater = new Deflater(5, true);
		try {
			deflater.setInput(rows);
			if (last) {
				deflater.finish();
			}
			ByteArrayOutputStream packed = new ByteArrayOutputStream(rows.length / 2);
			byte[] buffer = new byte[1 << 16];
			int length;
			do {
				length = deflater.deflate(buffer, 0, buffer.length, last ? Deflater.NO_FLUSH : Deflater.SYNC_FLUSH);
				packed.write(buffer, 0, length);
			} while (last ? !deflater.finished() : length == buffer.length);
			return new Strip(packed.toByteArray(), rows);
		} finally {
			deflater.end();
		}
	}

	/** Stores each byte as the difference with the pixel to the left or above, whichever is closer over the row. */
	private static void filter(byte[] row, byte[] above, byte[] to, int at) {
		long left = 0;
		long up = 0;
		for (int i = 0; i < row.length; i++) {
			left += Math.abs((byte) (row[i] - (i < 3 ? 0 : row[i - 3])));
			up += Math.abs((byte) (row[i] - above[i]));
		}
		boolean useLeft = left <= up;
		to[at] = (byte) (useLeft ? LEFT : ABOVE);
		for (int i = 0; i < row.length; i++) {
			to[at + 1 + i] = (byte) (row[i] - (useLeft ? i < 3 ? NONE : row[i - 3] : above[i]));
		}
	}

	private static void chunk(DataOutputStream out, String type, byte[] data) throws IOException {
		byte[] name = type.getBytes(StandardCharsets.US_ASCII);
		CRC32 check = new CRC32();
		check.update(name);
		check.update(data);
		out.writeInt(data.length);
		out.write(name);
		out.write(data);
		out.writeInt((int) check.getValue());
	}
}
