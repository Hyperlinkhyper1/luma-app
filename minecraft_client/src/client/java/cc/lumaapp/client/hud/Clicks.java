package cc.lumaapp.client.hud;

import java.util.ArrayDeque;
import net.minecraft.util.Util;

/** Counts mouse clicks over the last second. */
public final class Clicks {
	private static final ArrayDeque<Long> LEFT = new ArrayDeque<>();
	private static final ArrayDeque<Long> RIGHT = new ArrayDeque<>();

	private Clicks() {
	}

	public static void add(boolean left) {
		(left ? LEFT : RIGHT).add(Util.getMillis());
	}

	static int perSecond(boolean left) {
		ArrayDeque<Long> clicks = left ? LEFT : RIGHT;
		long since = Util.getMillis() - 1000;
		while (!clicks.isEmpty() && clicks.peek() < since) {
			clicks.poll();
		}
		return clicks.size();
	}
}
