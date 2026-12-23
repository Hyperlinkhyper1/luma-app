package cc.lumaapp.client.mixin;

import cc.lumaapp.client.wardrobe.Dressed;
import cc.lumaapp.client.wardrobe.EmotePose;
import cc.lumaapp.client.wardrobe.Worn;
import java.util.List;
import net.minecraft.client.renderer.entity.state.AvatarRenderState;
import org.jspecify.annotations.Nullable;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Unique;

@Mixin(AvatarRenderState.class)
abstract class AvatarRenderStateMixin implements Dressed {
	@Unique
	private List<Worn> luma$worn = List.of();
	@Unique
	private @Nullable EmotePose luma$emote;

	@Override
	public List<Worn> luma$worn() {
		return luma$worn;
	}

	@Override
	public @Nullable EmotePose luma$emote() {
		return luma$emote;
	}

	@Override
	public void luma$dress(List<Worn> worn, @Nullable EmotePose emote) {
		luma$worn = worn;
		luma$emote = emote;
	}
}
