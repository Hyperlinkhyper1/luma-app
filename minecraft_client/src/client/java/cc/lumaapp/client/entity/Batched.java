package cc.lumaapp.client.entity;

/** A renderer of models that hands what it can to the graphics card. */
public interface Batched {
	EntityBatch luma$batch();
}
