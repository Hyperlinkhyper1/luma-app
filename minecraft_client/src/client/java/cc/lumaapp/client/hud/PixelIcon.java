package cc.lumaapp.client.hud;

import cc.lumaapp.client.ui.Canvas;

/** The overlay's own small icons, drawn in the same pixels as the game's font. */
enum PixelIcon {
	GAUGE("..#####..", ".#.....#.", "#....#..#", "#...#...#", "#..##...#", ".#.....#."),
	SIGNAL("......##", "......##", "...##.##", "...##.##", "##.##.##", "##.##.##"),
	CLOCK(".#####.", "#..#..#", "#..#..#", "#..##.#", "#.....#", "#.....#", ".#####."),
	MOUSE(".#####.", "#..#..#", "#..#..#", "#######", "#.....#", "#.....#", ".#####."),
	TREE("..###..", ".#####.", "#######", "#######", "...#...", "...#...", "..###.."),
	SUN("#..#..#", "..###..", ".#####.", "#######", ".#####.", "..###..", "#..#..#"),
	MOON("..###..", ".###...", "###....", "###....", "###...#", ".#####.", "..###.."),
	PERSON("..###..", "..###..", "..###..", ".......", ".#####.", "#######", "#######"),
	SPEED("...#...", "##..#..", ".....#.", "#######", ".....#.", "##..#..", "...#..."),
	CALENDAR(".#...#.", "#######", "#.....#", "#.#.#.#", "#.....#", "#.#.#.#", "#######"),
	COMPASS("...#...", "..###..", "..###..", ".#####.", ".##.##.", "##...##", "#.....#"),
	HELMET(".#####.", "#######", "#######", "##...##", "##...##"),
	CHESTPLATE(".##...##.", "#########", "#########", "#.#####.#", "..#####..", "..#####..", "..#####.."),
	LEGGINGS("#######", "#######", "###.###", "##...##", "##...##", "##...##", "##...##"),
	BOOTS(".##...##.", ".##...##.", ".##...##.", "###...###", "###...###"),
	SWORD(".....##", "....##.", "#..##..", ".###...", "..#....", ".#.#...", "#......"),
	MUSIC("..#####", "..#...#", "..#...#", "..#...#", "###.###", "###.###"),
	PLAY("#...", "##..", "###.", "####", "###.", "##..", "#..."),
	PAUSE("##.##", "##.##", "##.##", "##.##", "##.##", "##.##"),
	PREVIOUS("#...#", "#..##", "#.###", "#..##", "#...#"),
	NEXT("#...#", "##..#", "###.#", "##..#", "#...#");

	private final String[] rows;
	private final int dots;

	PixelIcon(String... rows) {
		this.rows = rows;
		this.dots = (int) String.join("", rows).chars().filter(dot -> dot == '#').count();
	}

	/** In the middle of a box, each dot {@code size} pixels of the overlay wide. */
	void draw(Canvas c, float x, float y, float w, float h, int size, int color) {
		float left = x + (float) Math.floor((w - rows[0].length() * size) / 2);
		float top = y + (float) Math.floor((h - rows.length * size) / 2);
		float[] squares = new float[dots * 4];
		int at = 0;
		for (int row = 0; row < rows.length; row++) {
			for (int column = 0; column < rows[row].length(); column++) {
				if (rows[row].charAt(column) == '#') {
					squares[at++] = left + column * size;
					squares[at++] = top + row * size;
					squares[at++] = size;
					squares[at++] = 1;
				}
			}
		}
		c.squares(squares, color);
	}
}
