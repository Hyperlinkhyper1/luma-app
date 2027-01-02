package cc.lumaapp.client.scene;

/** Somewhere the player can be behind the menu: the village in some season and weather, or one of its shops. */
public sealed interface Place permits Look, Shop {
	/** Works out which blocks there are. Takes a while, so not on the game's own thread. */
	BlockGrid grid();

	/** How much light comes from all around, and how much from one side. */
	float skyLight(int channel);

	float moonLight(int channel);

	/** How strong lanterns are, as a share of what they are in the village at night. */
	float lampLight();

	/** What far blocks fade into. */
	int night();

	/** How far you can see, as a share of a clear night in the village. */
	float sight();

	int water();
}
