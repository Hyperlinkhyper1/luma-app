package cc.lumaapp.client.scene;

import cc.lumaapp.client.LumaClient;
import com.mojang.blaze3d.systems.RenderSystem;
import com.mojang.renderpearl.api.buffers.GpuBuffer;
import java.util.List;
import java.util.concurrent.CompletableFuture;
import net.minecraft.client.renderer.block.BlockStateModelSet;
import net.minecraft.util.Util;
import org.jspecify.annotations.Nullable;

/** One place on the graphics card, which stays while the next one is being built. */
final class Stage {
	private @Nullable BlockStateModelSet builtFrom;
	private @Nullable Place asked;
	private @Nullable CompletableFuture<PlaceMesh.Built> building;
	@Nullable Place shown;
	@Nullable GpuBuffer mesh;
	int indexCount;
	List<PlaceMesh.Door> doors = List.of();
	@Nullable Ground ground;

	/** Starts building what is wanted if needed. True once there is something to show. */
	boolean ready(BlockStateModelSet models, Place wanted) {
		if (models != builtFrom) {
			release();
			builtFrom = models;
		}
		if (!wanted.equals(asked)) {
			stopBuilding();
			asked = wanted;
			building = CompletableFuture.supplyAsync(() -> PlaceMesh.build(models, wanted), Util.backgroundExecutor());
		}
		if (building != null && building.isDone()) {
			try (PlaceMesh.Built built = building.join()) {
				if (mesh != null) {
					mesh.close();
				}
				indexCount = built.mesh().drawState().indexCount();
				mesh = RenderSystem.getDevice().createBuffer(() -> "luma place", 32, built.mesh().vertexBuffer());
				doors = built.doors();
				ground = built.ground();
				shown = asked;
			} catch (RuntimeException e) {
				LumaClient.LOGGER.error("Could not build {}", asked, e);
			}
			building = null;
		}
		return mesh != null;
	}

	void release() {
		stopBuilding();
		builtFrom = null;
		asked = null;
		shown = null;
		ground = null;
		doors = List.of();
		if (mesh != null) {
			mesh.close();
			mesh = null;
		}
	}

	private void stopBuilding() {
		if (building != null) {
			building.thenAccept(PlaceMesh.Built::close);
			building = null;
		}
	}
}
