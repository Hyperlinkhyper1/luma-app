package cc.lumaapp.client.packs;

import java.nio.file.Path;
import net.fabricmc.loader.api.FabricLoader;
import net.minecraft.client.Minecraft;

/** What can be downloaded in the game, and the folder it is read from. */
public enum PackKind {
	RESOURCE_PACK("resourcepack", "minecraft"),
	/** Only Iris reads shader packs in a Fabric game. */
	SHADER("shader", "iris");

	/** What Modrinth calls it. */
	final String type;
	final String loader;

	PackKind(String type, String loader) {
		this.type = type;
		this.loader = loader;
	}

	public Path folder() {
		return this == RESOURCE_PACK
			? Minecraft.getInstance().getResourcePackDirectory()
			: FabricLoader.getInstance().getGameDir().resolve("shaderpacks");
	}
}
