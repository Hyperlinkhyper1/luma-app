package cc.lumaapp.client.wardrobe;

import com.google.gson.JsonArray;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import java.util.EnumMap;
import java.util.List;
import java.util.Map;
import org.jspecify.annotations.Nullable;

/**
 * A movement the player can make. The launcher plays the same one from the
 * same file, in {@code emotes.dart}: a change to how it is read belongs in both.
 */
public final class Emote {
	/** Turns in degrees about x, y and z, then shifts in pixels along them. */
	static final int AXES = 6;
	private static final List<String> AXIS_IDS = List.of("rx", "ry", "rz", "px", "py", "pz");

	public final String id;
	/** Seconds for one round. */
	public final float length;
	/** Goes on until it is stopped. */
	public final boolean loops;
	private final Map<String, String> names;
	private final Map<Bone, @Nullable Track[]> bones;

	private Emote(String id, Map<String, String> names, float length, boolean loops, Map<Bone, @Nullable Track[]> bones) {
		this.id = id;
		this.names = names;
		this.length = length;
		this.loops = loops;
		this.bones = bones;
	}

	static Emote read(JsonObject json) {
		boolean loops = json.has("loops") && json.get("loops").getAsBoolean();
		Map<Bone, @Nullable Track[]> bones = new EnumMap<>(Bone.class);
		for (Map.Entry<String, JsonElement> bone : json.getAsJsonObject("bones").entrySet()) {
			@Nullable Track[] tracks = new Track[AXES];
			for (Map.Entry<String, JsonElement> axis : bone.getValue().getAsJsonObject().entrySet()) {
				tracks[AXIS_IDS.indexOf(axis.getKey())] = Track.read(axis.getValue().getAsJsonArray(), loops);
			}
			bones.put(Bone.of(bone.getKey()), tracks);
		}
		return new Emote(json.get("id").getAsString(), Catalogue.names(json), json.get("length").getAsFloat(), loops, bones);
	}

	public String name() {
		return Catalogue.inOwnLanguage(names);
	}

	/** Where {@code bone} is after {@code seconds}, or null when the emote leaves it alone. */
	float @Nullable [] pose(Bone bone, double seconds) {
		@Nullable Track[] tracks = bones.get(bone);
		if (tracks == null) {
			return null;
		}
		float t = (float) (loops ? seconds % length : seconds);
		float[] pose = new float[AXES];
		for (int axis = 0; axis < AXES; axis++) {
			Track track = tracks[axis];
			pose[axis] = track == null ? 0 : track.at(t);
		}
		return pose;
	}

	/**
	 * Values of one axis over time, with a smooth line through them that never
	 * goes past a key: it flattens out at every turning point.
	 */
	private record Track(float[] times, float[] values, float[] slopes) {
		static Track read(JsonArray keys, boolean loops) {
			int count = keys.size();
			float[] times = new float[count];
			float[] values = new float[count];
			for (int i = 0; i < count; i++) {
				times[i] = keys.get(i).getAsJsonArray().get(0).getAsFloat();
				values[i] = keys.get(i).getAsJsonArray().get(1).getAsFloat();
			}
			float[] slopes = new float[count];
			int last = count - 1;
			for (int i = 0; i < count; i++) {
				if (last == 0 || !loops && (i == 0 || i == last)) {
					continue;
				}
				float before = step(times, values, i == 0 ? last - 1 : i - 1);
				float after = step(times, values, i == last ? 0 : i);
				slopes[i] = before * after <= 0 ? 0 : 2 * before * after / (before + after);
			}
			return new Track(times, values, slopes);
		}

		private static float step(float[] times, float[] values, int from) {
			return (values[from + 1] - values[from]) / (times[from + 1] - times[from]);
		}

		float at(float t) {
			int last = times.length - 1;
			if (t <= times[0]) {
				return values[0];
			}
			if (t >= times[last]) {
				return values[last];
			}
			int i = 0;
			while (times[i + 1] < t) {
				i++;
			}
			float span = times[i + 1] - times[i];
			float s = (t - times[i]) / span;
			float s2 = s * s;
			float s3 = s2 * s;
			return (2 * s3 - 3 * s2 + 1) * values[i]
				+ (s3 - 2 * s2 + s) * span * slopes[i]
				+ (3 * s2 - 2 * s3) * values[i + 1]
				+ (s3 - s2) * span * slopes[i + 1];
		}
	}
}
