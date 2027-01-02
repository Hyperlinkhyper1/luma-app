package cc.lumaapp.client.wardrobe;

import cc.lumaapp.client.LumaClient;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import java.io.IOException;
import java.io.InputStream;
import java.nio.ByteBuffer;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import net.minecraft.client.renderer.rendertype.RenderType;
import net.minecraft.client.renderer.rendertype.RenderTypes;
import net.minecraft.resources.Identifier;
import org.jspecify.annotations.Nullable;

/** A cosmetic in the colors the player picked. {@code hand} is the only one gloves are on, null for both and for all else. */
public record Worn(Cosmetic cosmetic, String variant, @Nullable Bone hand, float offset, Identifier texture, int[] texels) {
	private static final int PNG_WIDTH_AT = 16;

	static Worn of(Cosmetic cosmetic, String wanted, @Nullable Bone hand, float offset) throws IOException {
		String variant = cosmetic.variantOr(wanted);
		String file = "textures/cosmetics/" + cosmetic.id + "_" + variant + ".png";
		try (InputStream in = Catalogue.open(file)) {
			ByteBuffer header = ByteBuffer.wrap(in.readNBytes(PNG_WIDTH_AT + 8));
			return new Worn(cosmetic, variant, hand, cosmetic.clampOffset(offset), LumaClient.id(file),
				new int[] {header.getInt(PNG_WIDTH_AT), header.getInt(PNG_WIDTH_AT + 4)});
		}
	}

	/** Something in the shop, which is not the player's until it is bought. Null when it can't be read. */
	public static @Nullable Worn inShop(Cosmetic cosmetic, String variant) {
		try {
			return of(cosmetic, variant, null, 0);
		} catch (IOException e) {
			LumaClient.LOGGER.warn("Could not show {}", cosmetic.id, e);
			return null;
		}
	}

	/** Reads an outfit's places. What this version of the client does not have is left out. */
	static List<Worn> readAll(JsonObject outfit) throws IOException {
		List<Worn> worn = new ArrayList<>();
		for (Map.Entry<String, JsonElement> place : outfit.entrySet()) {
			JsonObject item = place.getValue().getAsJsonObject();
			Cosmetic cosmetic = Catalogue.get().cosmetics.get(item.get("id").getAsString());
			if (cosmetic != null && cosmetic.slot.id().equals(place.getKey())) {
				worn.add(of(cosmetic, item.get("variant").getAsString(), handOf(cosmetic, item), offsetOf(cosmetic, item)));
			}
		}
		return List.copyOf(worn);
	}

	private static float offsetOf(Cosmetic cosmetic, JsonObject item) {
		if (!cosmetic.movable() || !item.has("offset")) {
			return 0;
		}
		JsonElement value = item.get("offset");
		if (!value.isJsonPrimitive() || !value.getAsJsonPrimitive().isNumber()) {
			return 0;
		}
		return cosmetic.clampOffset(value.getAsFloat());
	}

	private static @Nullable Bone handOf(Cosmetic cosmetic, JsonObject item) {
		if (cosmetic.slot != Slot.GLOVES || !item.has("hand")) {
			return null;
		}
		return switch (item.get("hand").getAsString()) {
			case "left" -> Bone.LEFT_ARM;
			case "right" -> Bone.RIGHT_ARM;
			default -> null;
		};
	}

	/** Which hands gloves are on: both, left or right. */
	public String hands() {
		return hand == null ? "both" : hand == Bone.LEFT_ARM ? "left" : "right";
	}

	/** How it is saved and sent. */
	JsonObject toJson() {
		JsonObject item = new JsonObject();
		item.addProperty("id", cosmetic.id);
		item.addProperty("variant", variant);
		if (hand != null) {
			item.addProperty("hand", hands());
		}
		if (cosmetic.movable() && offset != 0) {
			item.addProperty("offset", offset);
		}
		return item;
	}

	/** The parts to draw: gloves on one hand leave the other one bare. */
	List<Cosmetic.Part> parts() {
		return hand == null ? cosmetic.parts : cosmetic.parts.stream().filter(part -> part.bone == hand).toList();
	}

	RenderType renderType() {
		return cosmetic.translucent ? RenderTypes.entityTranslucent(texture) : RenderTypes.entityCutout(texture);
	}
}
