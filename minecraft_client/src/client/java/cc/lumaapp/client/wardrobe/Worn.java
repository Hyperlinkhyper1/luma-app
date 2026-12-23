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

/** A cosmetic in the colors the player picked. */
public record Worn(Cosmetic cosmetic, String variant, Identifier texture, int[] texels) {
	private static final int PNG_WIDTH_AT = 16;

	static Worn of(Cosmetic cosmetic, String wanted) throws IOException {
		String variant = cosmetic.variantOr(wanted);
		String file = "textures/cosmetics/" + cosmetic.id + "_" + variant + ".png";
		try (InputStream in = Catalogue.open(file)) {
			ByteBuffer header = ByteBuffer.wrap(in.readNBytes(PNG_WIDTH_AT + 8));
			return new Worn(cosmetic, variant, LumaClient.id(file), new int[] {header.getInt(PNG_WIDTH_AT), header.getInt(PNG_WIDTH_AT + 4)});
		}
	}

	/** Reads an outfit's places. What this version of the client does not have is left out. */
	static List<Worn> readAll(JsonObject outfit) throws IOException {
		List<Worn> worn = new ArrayList<>();
		for (Map.Entry<String, JsonElement> place : outfit.entrySet()) {
			JsonObject item = place.getValue().getAsJsonObject();
			Cosmetic cosmetic = Catalogue.get().cosmetics.get(item.get("id").getAsString());
			if (cosmetic != null && cosmetic.slot.id().equals(place.getKey())) {
				worn.add(of(cosmetic, item.get("variant").getAsString()));
			}
		}
		return List.copyOf(worn);
	}

	RenderType renderType() {
		return cosmetic.translucent ? RenderTypes.entityTranslucent(texture) : RenderTypes.entityCutout(texture);
	}
}
