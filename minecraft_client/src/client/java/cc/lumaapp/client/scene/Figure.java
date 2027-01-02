package cc.lumaapp.client.scene;

import net.minecraft.client.renderer.entity.state.AvatarRenderState;

/** Someone in a place, or a mannequin, with where their feet are. Only the player has the cosmetics of other mods. */
public record Figure(AvatarRenderState state, float x, float y, float z, boolean isPlayer) {
}
