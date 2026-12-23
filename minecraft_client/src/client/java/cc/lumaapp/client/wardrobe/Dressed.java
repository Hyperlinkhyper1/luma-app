package cc.lumaapp.client.wardrobe;

import java.util.List;
import org.jspecify.annotations.Nullable;

/** What a player's render state carries along for luma. Empty for who wears nothing of luma's. */
public interface Dressed {
	List<Worn> luma$worn();

	@Nullable EmotePose luma$emote();

	void luma$dress(List<Worn> worn, @Nullable EmotePose emote);
}
