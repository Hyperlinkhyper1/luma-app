using System;
using System.Collections.Generic;
using UnityEngine;

namespace Heirloom.Art
{
    /// <summary>The hand-painted look: every texture in the game, painted by code. Pale ones are tinted by the model.</summary>
    public static class Textures
    {
        const int Size = 512;

        public static readonly Dictionary<string, Func<Paper>> All = new()
        {
            ["plain"] = () => Brushed("#ffffff", .018f),
            ["grass"] = Grass,
            ["sand"] = Sand,
            ["dirt"] = Dirt,
            ["bark"] = Bark,
            ["wood"] = () => Wood(1),
            ["planks"] = () => Wood(4),
            ["floor"] = () => Wood(6),
            ["leaf"] = Leaf,
            ["needle"] = Needle,
            ["blade"] = Blade,
            ["petal"] = Petal,
            ["rings"] = Rings,
            ["roof"] = Roof,
            ["stone"] = Stone,
            ["cloth"] = Cloth,
            ["stripes"] = Stripes,
            ["dots"] = Dots,
            ["checks"] = Checks,
            ["hair"] = Hair,
            ["canvas"] = TentCloth,
            ["wallpaper"] = Wallpaper,
            ["plaster"] = () => Brushed("#ffffff", .03f),
            ["marble"] = Marble,
            ["asphalt"] = Asphalt,
            ["pavement"] = Pavement,
            ["bricks"] = Bricks,
            ["rug"] = Rug,
            ["straw"] = Straw,
            ["glass"] = Glass,
            ["blanket"] = Blanket,
        };

        static System.Random Dice(int seed) => new(seed);
        static float Next(System.Random r, float a, float b) => a + (float)r.NextDouble() * (b - a);
        static Color C(string hex) => Blob.Hex(hex);

        static Color Shade(Color c, float by) =>
            by >= 0 ? Color.Lerp(c, Color.white, by) : Color.Lerp(c, new Color(.24f, .13f, .3f), -by);

        static Paper Brushed(string color, float strength)
        {
            var c = C(color);
            return new Paper(Size, c).Each((u, v, _) =>
            {
                var wave = Noise.Layers(u * 4, v * 4, 3, 3, 4);
                var stroke = Noise.Soft(u * 6 + wave, v * 40, 8, 0) * .4f;
                stroke *= Mathf.Min(1, Mathf.Min(u, 1 - u) * 8) * Mathf.Min(1, Mathf.Min(v, 1 - v) * 8);
                return Shade(c, -Mathf.Clamp01(.5f + wave + stroke) * strength * 2);
            });
        }

        static Paper Grass()
        {
            var a = C("#86c95c");
            var b = C("#76bd55");
            var canvas = new Paper(Size, a).Each((u, v, _) =>
            {
                var n = Noise.Layers(u * 4, v * 4, 21, 4, 4);
                var fine = Noise.Layers(u * 40, v * 40, 25, 2, 40);
                return Shade(Color.Lerp(a, b, Soft.Step(0, 1, .5f + n * 1.5f)), fine * .1f);
            });
            var r = Dice(4);
            // Short soft strokes of the brush, light over dark, like mown grass seen from above.
            for (var i = 0; i < 1500; i++)
            {
                var x = Next(r, 0, 1);
                var y = Next(r, 0, 1);
                var tall = Next(r, .012f, .024f);
                canvas.Line(x, y, x + Next(r, -.006f, .006f), y + tall, .0045f, i % 3 > 0 ? C("#9ad86c") : C("#64ad4c"), Next(r, .18f, .42f));
            }
            for (var i = 0; i < 26; i++)
            {
                var x = Next(r, 0, 1);
                var y = Next(r, 0, 1);
                for (var k = -1; k <= 1; k++) canvas.Line(x + k * .006f, y, x + k * .015f, y + (k == 0 ? .028f : .02f), .006f, C("#aee37b"), .75f);
            }
            return canvas;
        }

        static Paper Sand()
        {
            var a = C("#f5e2b8");
            var b = C("#ebd09c");
            var canvas = new Paper(Size, a).Each((u, v, _) =>
            {
                var bend = Noise.Layers(u * 3, v * 3, 5, 3, 3);
                var ripple = Mathf.Sin((v * 7 + bend * 2.6f) * Mathf.PI * 2) * .5f + .5f;
                var where = Soft.Step(.4f, .75f, .5f + Noise.Layers(u * 2, v * 2, 6, 2, 2));
                return Shade(Color.Lerp(a, b, ripple * ripple * where * .5f + .25f + bend * .3f), Noise.Layers(u * 90, v * 90, 7, 2, 90) * .14f);
            });
            var r = Dice(9);
            for (var i = 0; i < 40; i++) canvas.Dot(Next(r, 0, 1), Next(r, 0, 1), Next(r, .002f, .004f), r.Next(2) == 0 ? C("#fffaf0") : C("#cfae78"), .7f);
            return canvas;
        }

        static Paper Dirt()
        {
            var a = C("#c39a6c");
            var b = C("#ab7f55");
            var canvas = new Paper(Size, a).Each((u, v, _) =>
                Shade(Color.Lerp(a, b, Soft.Step(0, 1, .5f + Noise.Layers(u * 5, v * 5, 31, 4, 5) * 1.5f)), Noise.Layers(u * 60, v * 60, 32, 2, 60) * .16f));
            var r = Dice(12);
            for (var i = 0; i < 30; i++)
            {
                var x = Next(r, 0, 1);
                var y = Next(r, 0, 1);
                var s = Next(r, .004f, .011f);
                var turn = Next(r, 0, 180);
                canvas.Oval(x, y - .003f, s * 1.15f, s * .85f, turn, C("#85603f"), .45f, .004f);
                canvas.Oval(x, y, s, s * .72f, turn, C("#d3b48e"), .9f);
                canvas.Oval(x - s * .15f, y + s * .2f, s * .5f, s * .3f, turn, C("#ead2b0"), .7f);
            }
            return canvas;
        }

        static Paper Bark()
        {
            var light = C("#b58a68");
            return new Paper(Size, light).Each((u, v, _) =>
            {
                var bend = Noise.Layers(u * 3, v * 2, 41, 3, 3) * .1f;
                var a = Noise.Layers((u + bend) * 14, v * 2, 44, 3, 14);
                var ridge = Mathf.Abs(a) * 2;
                var c = Color.Lerp(light, C("#cfa580"), Soft.Step(.1f, .8f, ridge));
                c = Color.Lerp(c, C("#7c5a49"), Soft.Step(.13f, 0, ridge) * .6f);
                return Shade(c, Noise.Layers(u * 40, v * 12, 47, 2, 40) * .16f);
            });
        }

        /// <summary>Boards side by side, or one piece, with the grain going up the picture.</summary>
        static Paper Wood(int boards)
        {
            return new Paper(Size, Color.white).Each((u, v, _) =>
            {
                var board = Mathf.FloorToInt(u * boards);
                var inside = u * boards - board;
                var tone = boards == 1 ? 0 : (Noise.Value(board, 3, 71) - .5f) * .16f;
                var slide = Noise.Value(board, 1, 5);
                // Long thin fibres, with here and there the pointed arches of a sawn board.
                var fibre = Noise.Layers(u * 48, v * 2, 62, 3, 48) * .5f + Noise.Layers(u * 128, v * 4, 64, 2, 128) * .4f;
                var arch = (inside - .5f + (slide - .5f) * .5f) * 2;
                var y = Mathf.Abs(Mathf.Repeat(v + slide, 1) - .5f) * 2;
                var ring = Mathf.Sin((arch * arch * 3.4f + y * 1.6f + Noise.Soft(u * 6, v * 4, 66, 4 * 1) * .0f) * Mathf.PI * 4);
                var c = Shade(Color.white, -.09f + tone * .5f - Mathf.Max(0, -tone));
                c = Shade(c, -Soft.Step(.35f, 1, ring) * .05f + fibre * .2f);
                if (boards > 1)
                {
                    var cut = Mathf.Repeat(v + Noise.Value(board, 9, 77), 1);
                    var edge = Mathf.Min(Mathf.Min(inside, 1 - inside) / boards, Mathf.Min(cut, 1 - cut));
                    c = Shade(c, Soft.Step(.012f, .005f, edge) * .25f);
                    c = Color.Lerp(c, new Color(.44f, .3f, .27f), Soft.Step(.0045f, .002f, edge) * .7f);
                }
                c.a = 1;
                return c;
            });
        }

        static Paper Leaf() => new Paper(256, Color.white).Each((u, v, _) =>
        {
            var x = Mathf.Abs(u - .5f) * 2;
            var c = Shade(new Color(1, 1, .97f), -.2f * (1 - v) - x * .06f);
            c = Shade(c, -Soft.Step(.1f, .02f, x) * .14f);
            var vein = Mathf.Abs(Mathf.Repeat(v * 5 - x * 1.1f, 1) - .5f);
            return Shade(c, Soft.Step(.09f, .02f, vein) * .12f);
        });

        static Paper Needle() => new Paper(256, Color.white).Each((u, v, _) =>
        {
            var x = Mathf.Abs(u - .5f) * 2;
            var line = Mathf.Sin((v * 11 - x * 3.4f) * Mathf.PI * 2) * .5f + .5f;
            var c = Shade(new Color(1, 1, .98f), -.26f * (1 - v) - line * .15f);
            return Shade(c, Soft.Step(.09f, .02f, x) * .15f);
        });

        static Paper Blade() => new Paper(128, Color.white).Each((u, v, _) => Shade(Color.white, -.26f * (1 - v) - Soft.Step(.12f, .02f, Mathf.Abs(u - .5f)) * .1f));

        static Paper Petal() => new Paper(128, Color.white).Each((u, v, _) => Shade(Color.white, -.2f * Soft.Step(.5f, 0, v) - Mathf.Max(0, Mathf.Sin(u * Mathf.PI * 10)) * .05f * v));

        static Paper Rings() => new Paper(256, C("#eccd9c")).Each((u, v, c) =>
            Shade(c, -Soft.Step(.3f, 1, Mathf.Sin((v * 5 + Noise.Soft(u * 6, v * 5, 4, 5) * .12f) * Mathf.PI * 2)) * .2f + Noise.Layers(u * 30, v * 30, 8, 2, 30) * .1f));

        static Paper Roof() => new Paper(Size, Color.white).Each((u, v, _) =>
        {
            var row = Mathf.FloorToInt(v * 6);
            var x = Mathf.Repeat(u * 6 + row % 2 * .5f, 1);
            var y = Mathf.Repeat(v * 6, 1);
            var round = y + (1 - Mathf.Sqrt(Mathf.Max(0, 1 - (x * 2 - 1) * (x * 2 - 1)))) * -.28f + .02f;
            var id = Noise.Value(Mathf.FloorToInt(Mathf.Repeat(u * 6 + row % 2 * .5f, 6)), row, 9);
            var c = Shade(Color.white, -.05f - id * .12f - y * .12f);
            return Shade(c, -Soft.Step(.07f, 0, Mathf.Abs(round)) * .5f);
        });

        static Paper Stone() => new Paper(Size, Color.white).Each((u, v, _) =>
        {
            var big = Noise.Layers(u * 3, v * 3, 91, 4, 3);
            var c = Shade(Color.white, -.07f + big * .22f + Noise.Layers(u * 50, v * 50, 95, 2, 50) * .12f);
            var moss = Soft.Step(.18f, .5f, Noise.Layers(u * 5, v * 5, 97, 4, 5));
            return Color.Lerp(c, new Color(.8f, .86f, .74f), moss * .45f);
        });

        static Paper Cloth() => new Paper(Size, Color.white).Each((u, v, _) =>
        {
            var weave = Mathf.Sin(u * Mathf.PI * 2 * 48) * Mathf.Sin(v * Mathf.PI * 2 * 48);
            return Shade(Color.white, -.05f - weave * .035f - Mathf.Clamp01(.5f + Noise.Layers(u * 4, v * 4, 8, 3, 4)) * .07f);
        });

        static Paper Stripes() => Cloth().Each((u, v, c) =>
        {
            var s = Mathf.Abs(Mathf.Repeat(v * 6 + Noise.Soft(u * 6, v * 6, 2, 6) * .06f, 1) - .5f);
            return Color.Lerp(c, c * new Color(.58f, .6f, .72f, 1), Soft.Step(.29f, .26f, s));
        });

        static Paper Dots()
        {
            var canvas = Cloth().Each((_, _, c) => c * new Color(.72f, .72f, .8f, 1));
            for (var y = 0; y < 8; y++)
            for (var x = 0; x < 8; x++)
                canvas.Dot((x + (y % 2) * .5f + .25f) / 8, (y + .5f) / 8, .024f, new Color(1, 1, .98f));
            return canvas;
        }

        static Paper Checks() => Cloth().Each((u, v, c) =>
        {
            float Band(float t) => Soft.Step(.27f, .23f, Mathf.Abs(Mathf.Repeat(t * 5, 1) - .5f));
            float Thin(float t) => Soft.Step(.035f, .015f, Mathf.Abs(Mathf.Repeat(t * 5 + .5f, 1) - .5f));
            var dark = (Band(u) + Band(v)) * .24f;
            c = Shade(c, -dark);
            return Color.Lerp(c, Color.white, Mathf.Max(Thin(u), Thin(v)) * .55f);
        });

        static Paper Hair() => new Paper(Size, Color.white).Each((u, v, _) =>
        {
            var bend = Noise.Layers(u * 3, v * 2, 14, 2, 3) * .05f;
            var c = Shade(Color.white, -.07f + Noise.Layers((u + bend) * 26, v * 2, 15, 3, 26) * .24f);
            return Shade(c, Soft.Step(.25f, .6f, Noise.Soft((u + bend) * 12, v * 2, 19, 12)) * .16f);
        });

        static Paper TentCloth()
        {
            var cream = C("#fbf0d6");
            var green = C("#7fb49a");
            var canvas = new Paper(Size, cream).Each((u, v, _) =>
            {
                var s = Mathf.Abs(Mathf.Repeat(u * 3 + Noise.Soft(u * 5, v * 5, 6, 5) * .02f, 1) - .5f);
                var c = Color.Lerp(cream, green, Soft.Step(.26f, .245f, s));
                c = Shade(c, -Mathf.Clamp01(.45f + Noise.Layers(u * 5, v * 5, 18, 3, 5)) * .16f);
                var seam = Soft.Step(.02f, .01f, Mathf.Abs(s - .275f)) * Soft.Step(.2f, .3f, Mathf.Abs(Mathf.Repeat(v * 26, 1) - .5f));
                return Color.Lerp(c, C("#5f8d78"), seam * .6f);
            });
            return canvas;
        }

        static Paper Wallpaper()
        {
            var canvas = new Paper(Size, C("#f6e6c8")).Each((u, v, c) =>
            {
                var s = Mathf.Abs(Mathf.Repeat(u * 4, 1) - .5f);
                c = Color.Lerp(c, C("#eed7b0"), Soft.Step(.27f, .25f, s));
                return Shade(c, -Mathf.Clamp01(.4f + Noise.Layers(u * 3, v * 3, 66, 3, 3)) * .08f);
            });
            for (var y = 0; y < 4; y++)
            for (var x = 0; x < 4; x++)
            {
                var cx = (x + .5f) / 4;
                var cy = (y + (x % 2) * .5f + .25f) / 4;
                canvas.Line(cx, cy - .035f, cx, cy, .006f, C("#93ad83"));
                canvas.Oval(cx + .014f, cy - .024f, .014f, .007f, 35, C("#a3bd90"));
                for (var p = 0; p < 5; p++)
                {
                    var a = p * Mathf.PI * 2 / 5 + .3f;
                    canvas.Dot(cx + Mathf.Cos(a) * .014f, cy + Mathf.Sin(a) * .014f, .0105f, C("#e59c84"));
                }
                canvas.Dot(cx, cy, .0075f, C("#fbe3a2"));
            }
            return canvas;
        }

        static Paper Marble()
        {
            var a = C("#f6ead9");
            var b = C("#c98f6f");
            return new Paper(Size, a).Each((u, v, _) =>
            {
                var x = u * 3;
                var y = v * 3;
                var diamond = Mathf.Abs(Mathf.Repeat(x, 1) - .5f) + Mathf.Abs(Mathf.Repeat(y, 1) - .5f);
                var small = Mathf.Abs(Mathf.Repeat(x + .5f, 1) - .5f) + Mathf.Abs(Mathf.Repeat(y + .5f, 1) - .5f);
                var vein = Mathf.Abs(Noise.Layers(u * 4, v * 4, 81, 3, 4));
                var c = Shade(a, -Soft.Step(.06f, 0, vein) * .12f);
                c = Color.Lerp(c, b, Soft.Step(.15f, .14f, small));
                c = Color.Lerp(c, C("#dcc3a5"), Soft.Step(.012f, .006f, Mathf.Abs(diamond - .5f)) * .9f);
                return c;
            });
        }

        static Paper Asphalt()
        {
            var canvas = new Paper(Size, C("#7f8292")).Each((u, v, c) =>
                Shade(c, Noise.Layers(u * 5, v * 5, 51, 4, 5) * .16f));
            var r = Dice(8);
            for (var i = 0; i < 240; i++)
                canvas.Dot(Next(r, 0, 1), Next(r, 0, 1), Next(r, .002f, .005f), r.Next(2) == 0 ? C("#9a9dab") : C("#6a6d7e"), .8f);
            return canvas;
        }

        static Paper Pavement() => new Paper(Size, C("#dfd3c3")).Each((u, v, c) =>
        {
            var row = Mathf.FloorToInt(v * 4);
            var x = Mathf.Repeat(u * 4 + (row % 2) * .5f, 1);
            var y = Mathf.Repeat(v * 4, 1);
            var id = Noise.Value(Mathf.FloorToInt(Mathf.Repeat(u * 4 + (row % 2) * .5f, 4)), row, 5);
            var edge = Mathf.Min(Mathf.Min(x, 1 - x), Mathf.Min(y, 1 - y)) + Noise.Soft(u * 24, v * 24, 3, 24) * .012f;
            c = Shade(c, (id - .5f) * .2f + Noise.Layers(u * 6, v * 6, 13, 3, 6) * .1f);
            c = Shade(c, Soft.Step(.11f, .06f, edge) * .3f);
            return Color.Lerp(c, C("#a5968c"), Soft.Step(.045f, .025f, edge));
        });

        static Paper Bricks() => new Paper(Size, Color.white).Each((u, v, _) =>
        {
            const int rows = 10;
            var row = Mathf.FloorToInt(v * rows);
            var sx = u * 5 + (row % 2) * .5f;
            var x = Mathf.Repeat(sx, 1);
            var y = Mathf.Repeat(v * rows, 1);
            var id = Noise.Value(Mathf.FloorToInt(Mathf.Repeat(sx, 5)), row, 15);
            var edge = Mathf.Min(Mathf.Min(x, 1 - x) * 2, Mathf.Min(y, 1 - y)) + Noise.Soft(u * 30, v * 30, 3, 30) * .03f;
            var c = Shade(Color.white, -.05f - id * .2f);
            c = Shade(c, Soft.Step(.6f, .85f, y) * .3f);
            return Color.Lerp(c, new Color(.98f, .92f, .86f), Soft.Step(.13f, .08f, edge) * .85f);
        });

        static Paper Rug()
        {
            var canvas = new Paper(Size, C("#cf6f5f")).Each((u, v, _) =>
            {
                var d = Mathf.Max(Mathf.Abs(u - .5f), Mathf.Abs(v - .5f)) * 2;
                var c = d > .9f ? C("#f3dfb4") : d > .78f ? C("#4f8a8b") : d > .74f ? C("#f3dfb4") : C("#cf6f5f");
                var knit = Mathf.Sin(u * Mathf.PI * 2 * 64) * Mathf.Sin(v * Mathf.PI * 2 * 64);
                return Shade(c, -.04f - knit * .06f);
            });
            for (var k = 4; k > 0; k--)
            {
                var s = k * .075f;
                var c = k % 2 == 0 ? C("#f3dfb4") : k == 1 ? C("#e9b44c") : C("#4f8a8b");
                canvas.Shape(.5f, .5f, s + .02f, (x, y) => (Mathf.Abs(x) + Mathf.Abs(y) - s) * .7f, c);
            }
            return canvas;
        }

        static Paper Straw() => new Paper(Size, C("#f0cf7e")).Each((u, v, c) =>
        {
            var x = Mathf.Repeat(u * 14, 1);
            var y = Mathf.Repeat(v * 14, 1);
            var over = (Mathf.FloorToInt(u * 14) + Mathf.FloorToInt(v * 14)) % 2 == 0;
            var across = over ? y : x;
            c = Shade(c, (over ? .12f : -.03f) - Soft.Step(.3f, .5f, Mathf.Abs(across - .5f)) * .3f);
            return c;
        });

        static Paper Glass() => new Paper(Size, C("#a7dbe8")).Each((u, v, c) =>
        {
            c = Color.Lerp(C("#86c2dc"), C("#c9eef2"), .5f - .5f * Mathf.Cos(v * Mathf.PI * 2));
            var s = Mathf.Repeat(u + v, 1);
            var wide = Soft.Step(.1f, .09f, Mathf.Abs(s - .35f));
            var thin = Soft.Step(.025f, .018f, Mathf.Abs(s - .52f));
            return Color.Lerp(c, Color.white, Mathf.Max(wide, thin) * .45f);
        });

        static Paper Blanket()
        {
            string[] tones = { "#7fb7be", "#f2cc8f", "#e07a5f", "#81b29a", "#f4f1de", "#d9a5b3" };
            return new Paper(Size, Color.white).Each((u, v, _) =>
            {
                var x = Mathf.FloorToInt(u * 6);
                var y = Mathf.FloorToInt(v * 6);
                var c = C(tones[(x * 5 + y * 4 + (x * y + y * y) % 5) % tones.Length]);
                var fx = Mathf.Repeat(u * 6, 1);
                var fy = Mathf.Repeat(v * 6, 1);
                var edge = Mathf.Min(Mathf.Min(fx, 1 - fx), Mathf.Min(fy, 1 - fy));
                var stitch = Soft.Step(.03f, .015f, Mathf.Abs(edge - .1f)) * (Mathf.Repeat((fx + fy) * 7, 1) > .45f ? 1 : 0);
                c = Color.Lerp(c, Color.white, stitch * .65f);
                return Shade(c, -Soft.Step(.05f, 0, edge) * .3f);
            });
        }
    }
}
