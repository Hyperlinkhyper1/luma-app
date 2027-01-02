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
            ["plain"] = () => Brushed("#ffffff", .024f),
            ["grass"] = Grass,
            ["sand"] = Sand,
            ["dirt"] = Dirt,
            ["bark"] = Bark,
            ["wood"] = () => Wood(1),
            ["planks"] = () => Wood(4),
            ["floor"] = () => Wood(6),
            ["canopy"] = Canopy,
            ["canopy_core"] = CanopyCore,
            ["pine"] = Pine,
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
            ["plaster"] = () => Brushed("#ffffff", .04f),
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
            by >= 0 ? Color.Lerp(c, new Color(1f, .99f, .94f), by) : Color.Lerp(c, new Color(.19f, .14f, .24f), -by);

        static Paper Brushed(string color, float strength)
        {
            var c = C(color);
            return new Paper(Size, c).Each((u, v, _) =>
            {
                var wave = Noise.Layers(u * 4, v * 4, 3, 3, 4);
                var stroke = Noise.Soft(u * 6 + wave, v * 40, 8, 0) * .45f;
                stroke *= Mathf.Min(1, Mathf.Min(u, 1 - u) * 8) * Mathf.Min(1, Mathf.Min(v, 1 - v) * 8);
                return Shade(c, -Mathf.Clamp01(.5f + wave + stroke) * strength * 2.2f);
            });
        }

        /// <summary>Deep lush painterly meadow ground that 3D grass blades grow seamlessly out of.</summary>
        static Paper Grass()
        {
            var deep = C("#466b2e");
            var mid = C("#5d8237");
            var warm = C("#7b9c42");
            var canvas = new Paper(Size, mid).Each((u, v, _) =>
            {
                var broad = Noise.Layers(u * 3, v * 3, 21, 4, 3);
                var patch = Noise.Layers(u * 7, v * 7, 29, 3, 7);
                var fine = Noise.Layers(u * 36, v * 36, 25, 2, 36);
                var c = Color.Lerp(deep, mid, Soft.Step(0, 1, .52f + broad * 1.4f));
                c = Color.Lerp(c, warm, Soft.Step(.1f, .85f, .45f + patch * 1.3f) * .55f);
                return Shade(c, fine * .10f);
            });
            var r = Dice(4);
            // Soft directional painterly brush dabs in layered sage-forest and warm olive greens.
            for (var i = 0; i < 2400; i++)
            {
                var x = Next(r, 0, 1);
                var y = Next(r, 0, 1);
                var lean = Next(r, -.010f, .016f);
                var tall = Next(r, .016f, .036f);
                var col = i % 5 == 0 ? C("#395d28") : i % 3 == 0 ? C("#87a648") : C("#547932");
                canvas.Line(x, y, x + lean, y + tall, Next(r, .005f, .011f), col, Next(r, .16f, .34f), .004f);
            }
            return canvas;
        }

        static Paper Sand()
        {
            var a = C("#eed6a3");
            var b = C("#dcbe85");
            var canvas = new Paper(Size, a).Each((u, v, _) =>
            {
                var bend = Noise.Layers(u * 3, v * 3, 5, 3, 3);
                var ripple = Mathf.Sin((v * 6 + bend * 2.4f) * Mathf.PI * 2) * .5f + .5f;
                var where = Soft.Step(.35f, .75f, .5f + Noise.Layers(u * 2, v * 2, 6, 2, 2));
                return Shade(Color.Lerp(a, b, ripple * ripple * where * .48f + .22f + bend * .28f), Noise.Layers(u * 80, v * 80, 7, 2, 80) * .12f);
            });
            var r = Dice(9);
            for (var i = 0; i < 55; i++)
                canvas.Dot(Next(r, 0, 1), Next(r, 0, 1), Next(r, .002f, .0045f), r.Next(3) == 0 ? C("#fff5dc") : C("#b8955d"), .65f);
            return canvas;
        }

        /// <summary>Warm sandy-ochre painterly earth path with dark soil pebbles and soft brushwork.</summary>
        static Paper Dirt()
        {
            var warm = C("#bfa370");
            var deep = C("#a28456");
            var loam = C("#886c45");
            var canvas = new Paper(Size, warm).Each((u, v, _) =>
            {
                var broad = Noise.Layers(u * 4, v * 4, 31, 4, 4);
                var mottling = Noise.Layers(u * 10, v * 10, 35, 3, 10);
                var grain = Noise.Layers(u * 56, v * 56, 32, 2, 56);
                var c = Color.Lerp(deep, warm, Soft.Step(0, 1, .52f + broad * 1.45f));
                c = Color.Lerp(c, loam, Soft.Step(.25f, .8f, mottling + .4f) * .25f);
                return Shade(c, grain * .11f);
            });
            var r = Dice(12);
            // Soft painterly earth brushstrokes.
            for (var i = 0; i < 520; i++)
            {
                var x = Next(r, 0, 1);
                var y = Next(r, 0, 1);
                canvas.Oval(x, y, Next(r, .016f, .042f), Next(r, .008f, .022f), Next(r, 0, 180),
                    i % 2 == 0 ? C("#ceb484") : C("#91744a"), Next(r, .09f, .19f), .008f);
            }
            // Small organic dark earth pebbles and warm ochre gravel flecks, like a hand-painted footpath.
            for (var i = 0; i < 68; i++)
            {
                var x = Next(r, 0, 1);
                var y = Next(r, 0, 1);
                var s = Next(r, .0035f, .0090f);
                var turn = Next(r, 0, 180);
                var dark = i % 3 != 0;
                canvas.Oval(x, y - .0025f, s * 1.15f, s * .85f, turn, C("#5c452b"), .38f, .003f);
                canvas.Oval(x, y, s, s * .72f, turn, dark ? C("#775a38") : C("#cdb382"), .82f, .0015f);
                if (!dark) canvas.Oval(x - s * .15f, y + s * .18f, s * .45f, s * .28f, turn, C("#dfd0a6"), .5f);
            }
            return canvas;
        }

        static Paper Bark()
        {
            var mid = C("#8e6243");
            return new Paper(Size, mid).Each((u, v, _) =>
            {
                var bend = Noise.Layers(u * 3, v * 2, 41, 3, 3) * .11f;
                var a = Noise.Layers((u + bend) * 14, v * 2, 44, 3, 14);
                var ridge = Mathf.Abs(a) * 2;
                var c = Color.Lerp(mid, C("#b5845d"), Soft.Step(.12f, .82f, ridge));
                c = Color.Lerp(c, C("#4d3124"), Soft.Step(.16f, 0, ridge) * .72f);
                return Shade(c, Noise.Layers(u * 40, v * 12, 47, 2, 40) * .16f);
            });
        }

        /// <summary>Boards side by side, or one piece, with warm painterly grain and crisp joints.</summary>
        static Paper Wood(int boards)
        {
            return new Paper(Size, Color.white).Each((u, v, _) =>
            {
                var board = Mathf.FloorToInt(u * boards);
                var inside = u * boards - board;
                var tone = boards == 1 ? 0 : (Noise.Value(board, 3, 71) - .5f) * .22f;
                var slide = Noise.Value(board, 1, 5);
                var fibre = Noise.Layers(u * 44, v * 2, 62, 3, 44) * .5f + Noise.Layers(u * 120, v * 4, 64, 2, 120) * .35f;
                var arch = (inside - .5f + (slide - .5f) * .5f) * 2;
                var y = Mathf.Abs(Mathf.Repeat(v + slide, 1) - .5f) * 2;
                var ring = Mathf.Sin((arch * arch * 3.4f + y * 1.6f) * Mathf.PI * 4);
                var c = Shade(new Color(1f, .99f, .96f), -.10f + tone * .55f - Mathf.Max(0, -tone) * .8f);
                c = Shade(c, -Soft.Step(.35f, 1, ring) * .07f + fibre * .22f);
                if (boards > 1)
                {
                    var cut = Mathf.Repeat(v + Noise.Value(board, 9, 77), 1);
                    var edge = Mathf.Min(Mathf.Min(inside, 1 - inside) / boards, Mathf.Min(cut, 1 - cut));
                    c = Shade(c, Soft.Step(.014f, .0055f, edge) * .22f);
                    c = Color.Lerp(c, new Color(.34f, .21f, .17f), Soft.Step(.0055f, .0022f, edge) * .82f);
                }
                c.a = 1;
                return c;
            });
        }

        /// <summary>A lush painterly bouquet of overlapping plump scalloped leaves (alpha-clipped) for tree and bush canopies.</summary>
        static Paper Canopy()
        {
            // Fill transparent background with soft warm leaf-white RGB so mipmaps never bleed dark fringes.
            var canvas = new Paper(Size, new Color(.84f, .88f, .76f, 0f));
            var r = Dice(317);

            void Dab(float cx, float cy, float rx, float ry, float deg, Color col, float hi)
            {
                var rad = deg * Mathf.Deg2Rad;
                var ca = Mathf.Cos(rad);
                var sa = Mathf.Sin(rad);
                var reach = Mathf.Max(rx, ry) + .025f;
                var x0 = Mathf.Max(0, Mathf.FloorToInt((cx - reach) * Size));
                var x1 = Mathf.Min(Size - 1, Mathf.CeilToInt((cx + reach) * Size));
                var y0 = Mathf.Max(0, Mathf.FloorToInt((cy - reach) * Size));
                var y1 = Mathf.Min(Size - 1, Mathf.CeilToInt((cy + reach) * Size));
                for (var py = y0; py <= y1; py++)
                for (var px = x0; px <= x1; px++)
                {
                    var dx = (px + .5f) / Size - cx;
                    var dy = (py + .5f) / Size - cy;
                    var u = (dx * ca + dy * sa) / rx;
                    var v = (dy * ca - dx * sa) / ry;
                    var ang = Mathf.Atan2(v, u);
                    var wobble = 1f + .08f * Mathf.Sin(ang * 3f + deg) + .045f * Mathf.Cos(ang * 5f - deg);
                    var dist = Mathf.Sqrt(u * u + v * v) / wobble;
                    var d = (dist - 1f) * Mathf.Min(rx, ry);
                    var a = Mathf.Clamp01(.5f - d / .015f);
                    if (a <= 0) continue;
                    // Distinct gouache leaf modeling: shaded lower rim, juicy sunlit top edge so every leaf reads cleanly.
                    var lift = Mathf.Clamp01(.48f + v * .48f - u * .16f);
                    var rimShadow = Soft.Step(.72f, 1.0f, dist) * Mathf.Clamp01(.55f - v * .65f);
                    var brush = Noise.Soft((px + .5f) / Size * 24, (py + .5f) / Size * 24, 91) * .06f;
                    var c = Shade(col, (lift - .46f) * hi - rimShadow * .20f + brush);
                    var idx = py * Size + px;
                    var old = canvas.pixels[idx];
                    var mixRgb = old.a > .05f ? Color.Lerp(old, c, a) : c;
                    mixRgb.a = Mathf.Max(old.a, a);
                    canvas.pixels[idx] = mixRgb;
                }
            }

            // Outer ring of 10 plump scalloped leaf dabs creating a soft cloud-like botanical silhouette.
            for (var i = 0; i < 10; i++)
            {
                var ang = i * Mathf.PI * 2f / 10f + Next(r, -.16f, .16f);
                var dist = Next(r, .22f, .29f);
                var cx = .5f + Mathf.Cos(ang) * dist;
                var cy = .49f + Mathf.Sin(ang) * dist;
                var tone = Mathf.Lerp(.74f, .90f, cy);
                Dab(cx, cy, Next(r, .125f, .155f), Next(r, .105f, .135f), ang * Mathf.Rad2Deg + Next(r, -22, 22),
                    new Color(tone * .95f, tone, tone * .92f), .24f);
            }
            // Middle overlapping lush leaf ring with subtle overlap depth.
            for (var i = 0; i < 8; i++)
            {
                var ang = (i + .4f) * Mathf.PI * 2f / 8f + Next(r, -.18f, .18f);
                var dist = Next(r, .11f, .17f);
                var cx = .5f + Mathf.Cos(ang) * dist;
                var cy = .51f + Mathf.Sin(ang) * dist;
                var tone = Mathf.Lerp(.82f, .96f, cy);
                Dab(cx, cy, Next(r, .12f, .15f), Next(r, .10f, .13f), ang * Mathf.Rad2Deg + Next(r, -26, 26),
                    new Color(tone * .97f, tone, tone * .91f), .26f);
            }
            // Soft layered inner crown leaves (balanced gouache tone, never blown-out white!).
            for (var i = 0; i < 4; i++)
            {
                var ang = i * Mathf.PI * .5f + .55f;
                var cx = .50f + Mathf.Cos(ang) * .06f;
                var cy = .53f + Mathf.Sin(ang) * .06f;
                var tone = .91f + (i % 2) * .05f;
                Dab(cx, cy, Next(r, .11f, .135f), Next(r, .095f, .12f), Next(r, 0, 180),
                    new Color(tone * .98f, tone, tone * .91f), .20f);
            }
            return canvas;
        }

        /// <summary>Opaque painterly leaf-dab fill for the shadowed heart of a tree crown.</summary>
        static Paper CanopyCore()
        {
            var canvas = new Paper(Size, new Color(.74f, .78f, .74f));
            var r = Dice(409);
            for (var i = 0; i < 240; i++)
            {
                var x = Next(r, 0, 1);
                var y = Next(r, 0, 1);
                var t = Next(r, .64f, .98f);
                canvas.Oval(x, y, Next(r, .05f, .095f), Next(r, .04f, .08f), Next(r, 0, 180),
                    new Color(t * .96f, t, t * .92f), .78f, .012f);
            }
            return canvas;
        }

        /// <summary>Soft painterly conifer bough spray (alpha-clipped) for cozy storybook pines.</summary>
        static Paper Pine()
        {
            var canvas = new Paper(Size, new Color(.80f, .86f, .78f, 0f));
            var r = Dice(521);

            void Tuft(float x0, float y0, float x1, float y1, float w, Color col)
            {
                var bx = x1 - x0;
                var by = y1 - y0;
                var len = Mathf.Sqrt(bx * bx + by * by);
                var px0 = Mathf.Max(0, Mathf.FloorToInt((Mathf.Min(x0, x1) - w - .03f) * Size));
                var px1 = Mathf.Min(Size - 1, Mathf.CeilToInt((Mathf.Max(x0, x1) + w + .03f) * Size));
                var py0 = Mathf.Max(0, Mathf.FloorToInt((Mathf.Min(y0, y1) - w - .03f) * Size));
                var py1 = Mathf.Min(Size - 1, Mathf.CeilToInt((Mathf.Max(y0, y1) + w + .03f) * Size));
                for (var py = py0; py <= py1; py++)
                for (var px = px0; px <= px1; px++)
                {
                    var dx = (px + .5f) / Size - x0;
                    var dy = (py + .5f) / Size - y0;
                    var t = Mathf.Clamp01((dx * bx + dy * by) / Mathf.Max(len * len, 1e-6f));
                    var ex = dx - bx * t;
                    var ey = dy - by * t;
                    // Soft plumper belly tapering smoothly to a rounded brush tip.
                    var rad = w * (.55f + .55f * Mathf.Sin(t * Mathf.PI));
                    var d = Mathf.Sqrt(ex * ex + ey * ey) - rad;
                    var a = Mathf.Clamp01(.5f - d / .016f);
                    if (a <= 0) continue;
                    var c = Shade(col, (t - .35f) * .28f + Noise.Soft((px + .5f) / Size * 28, (py + .5f) / Size * 28, 33) * .05f);
                    var idx = py * Size + px;
                    var old = canvas.pixels[idx];
                    var mixRgb = old.a > .05f ? Color.Lerp(old, c, a) : c;
                    mixRgb.a = Mathf.Max(old.a, a);
                    canvas.pixels[idx] = mixRgb;
                }
            }

            // Fanning feathery conifer sprays from root (u=0.5, v=0.1) outward and upward to (v=0.92).
            for (var layer = 0; layer < 2; layer++)
            {
                var count = layer == 0 ? 11 : 8;
                for (var i = 0; i < count; i++)
                {
                    var k = (i + .5f) / count - .5f;
                    var spread = k * (layer == 0 ? 1.55f : 1.15f);
                    var len = (layer == 0 ? .66f : .56f) * (1f - Mathf.Abs(k) * .42f) * Next(r, .9f, 1.06f);
                    var sx = .5f + k * .08f;
                    var sy = .12f + layer * .1f;
                    var ex = sx + Mathf.Sin(spread) * len * .72f;
                    var ey = sy + Mathf.Cos(spread) * len;
                    var tone = Mathf.Lerp(.70f, .96f, layer * .45f + (1f - Mathf.Abs(k) * 1.4f) * .45f);
                    Tuft(sx, sy, ex, ey, layer == 0 ? .092f : .082f, new Color(tone * .94f, tone, tone * .95f));
                }
            }
            return canvas;
        }

        static Paper Leaf() => new Paper(256, Color.white).Each((u, v, _) =>
        {
            var x = Mathf.Abs(u - .5f) * 2;
            var c = Shade(new Color(1, 1, .95f), -.24f * (1 - v) - x * .08f);
            c = Shade(c, -Soft.Step(.1f, .02f, x) * .12f);
            var vein = Mathf.Abs(Mathf.Repeat(v * 4.5f - x * 1.0f, 1) - .5f);
            return Shade(c, Soft.Step(.09f, .02f, vein) * .1f);
        });

        static Paper Needle() => new Paper(256, Color.white).Each((u, v, _) =>
        {
            var x = Mathf.Abs(u - .5f) * 2;
            var line = Mathf.Sin((v * 9 - x * 2.8f) * Mathf.PI * 2) * .5f + .5f;
            var c = Shade(new Color(1, 1, .96f), -.28f * (1 - v) - line * .12f);
            return Shade(c, Soft.Step(.09f, .02f, x) * .12f);
        });

        static Paper Blade() => new Paper(128, Color.white).Each((u, v, _) => Shade(new Color(1, 1, .95f), -.28f * (1 - v) - Soft.Step(.12f, .02f, Mathf.Abs(u - .5f)) * .1f));

        static Paper Petal() => new Paper(128, Color.white).Each((u, v, _) => Shade(Color.white, -.22f * Soft.Step(.55f, 0, v) - Mathf.Max(0, Mathf.Sin(u * Mathf.PI * 8)) * .05f * v));

        static Paper Rings() => new Paper(256, C("#e4c08b")).Each((u, v, c) =>
            Shade(c, -Soft.Step(.3f, 1, Mathf.Sin((v * 5 + Noise.Soft(u * 6, v * 5, 4, 5) * .12f) * Mathf.PI * 2)) * .24f + Noise.Layers(u * 30, v * 30, 8, 2, 30) * .12f));

        /// <summary>Staggered painterly roof shingles with rich per-tile tonal variation and deep course shadows.</summary>
        static Paper Roof() => new Paper(Size, Color.white).Each((u, v, _) =>
        {
            const int rows = 7;
            const int cols = 6;
            var row = Mathf.FloorToInt(v * rows);
            var sx = u * cols + (row % 2) * .5f;
            var col = Mathf.FloorToInt(Mathf.Repeat(sx, cols));
            var x = Mathf.Repeat(sx, 1);
            var y = Mathf.Repeat(v * rows, 1);
            var idA = Noise.Value(col, row, 9);
            var idB = Noise.Value(col, row, 27);
            var brush = Noise.Layers(u * 18, v * 28, 43, 2, 18) * .09f;
            // Rich per-shingle value and warm-to-cool hue variation (like hand-painted terracotta tiles).
            var warmShift = (idB - .5f) * .16f;
            var baseCol = new Color(1f + warmShift * .6f, 1f + warmShift * .2f, 1f - warmShift * .8f);
            var c = Shade(baseCol, (idA - .52f) * .34f - (1 - y) * .14f + brush);
            // Soft sunlit bevel near top/middle of each tile, dark shadow crease under each bottom overhang.
            var sideGap = Soft.Step(.055f, .018f, Mathf.Min(x, 1 - x));
            var botLip = Soft.Step(.13f, .02f, y);
            var topHi = Soft.Step(.18f, .04f, Mathf.Abs(y - .82f)) * (1 - sideGap);
            c = Shade(c, topHi * .12f);
            c = Shade(c, -Mathf.Max(sideGap * .45f, botLip * .58f));
            c.a = 1;
            return c;
        });

        static Paper Stone() => new Paper(Size, Color.white).Each((u, v, _) =>
        {
            var big = Noise.Layers(u * 3, v * 3, 91, 4, 3);
            var grain = Noise.Layers(u * 42, v * 42, 95, 2, 42);
            var c = Shade(new Color(1f, .98f, .94f), -.08f + big * .26f + grain * .13f);
            var moss = Soft.Step(.14f, .52f, Noise.Layers(u * 5, v * 5, 97, 4, 5));
            return Color.Lerp(c, new Color(.64f, .76f, .48f), moss * .42f);
        });

        static Paper Cloth() => new Paper(Size, Color.white).Each((u, v, _) =>
        {
            var weave = Mathf.Sin(u * Mathf.PI * 2 * 48) * Mathf.Sin(v * Mathf.PI * 2 * 48);
            return Shade(Color.white, -.06f - weave * .04f - Mathf.Clamp01(.5f + Noise.Layers(u * 4, v * 4, 8, 3, 4)) * .09f);
        });

        static Paper Stripes() => Cloth().Each((u, v, c) =>
        {
            var s = Mathf.Abs(Mathf.Repeat(v * 6 + Noise.Soft(u * 6, v * 6, 2, 6) * .06f, 1) - .5f);
            return Color.Lerp(c, c * new Color(.56f, .58f, .70f, 1), Soft.Step(.29f, .26f, s));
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
            var c = Shade(Color.white, -.08f + Noise.Layers((u + bend) * 26, v * 2, 15, 3, 26) * .26f);
            return Shade(c, Soft.Step(.22f, .6f, Noise.Soft((u + bend) * 12, v * 2, 19, 12)) * .18f);
        });

        static Paper TentCloth()
        {
            var cream = C("#f3e3c2");
            var green = C("#3b7362");
            var canvas = new Paper(Size, cream).Each((u, v, _) =>
            {
                var s = Mathf.Abs(Mathf.Repeat(u * 3 + Noise.Soft(u * 5, v * 5, 6, 5) * .02f, 1) - .5f);
                var c = Color.Lerp(cream, green, Soft.Step(.26f, .245f, s));
                c = Shade(c, -Mathf.Clamp01(.45f + Noise.Layers(u * 5, v * 5, 18, 3, 5)) * .18f);
                var seam = Soft.Step(.02f, .01f, Mathf.Abs(s - .275f)) * Soft.Step(.2f, .3f, Mathf.Abs(Mathf.Repeat(v * 26, 1) - .5f));
                return Color.Lerp(c, C("#2a5448"), seam * .65f);
            });
            return canvas;
        }

        static Paper Wallpaper()
        {
            var canvas = new Paper(Size, C("#f2dfc0")).Each((u, v, c) =>
            {
                var s = Mathf.Abs(Mathf.Repeat(u * 4, 1) - .5f);
                c = Color.Lerp(c, C("#e7cda3"), Soft.Step(.27f, .25f, s));
                return Shade(c, -Mathf.Clamp01(.4f + Noise.Layers(u * 3, v * 3, 66, 3, 3)) * .09f);
            });
            for (var y = 0; y < 4; y++)
            for (var x = 0; x < 4; x++)
            {
                var cx = (x + .5f) / 4;
                var cy = (y + (x % 2) * .5f + .25f) / 4;
                canvas.Line(cx, cy - .035f, cx, cy, .006f, C("#7a9868"));
                canvas.Oval(cx + .014f, cy - .024f, .014f, .007f, 35, C("#8aa975"));
                for (var p = 0; p < 5; p++)
                {
                    var a = p * Mathf.PI * 2 / 5 + .3f;
                    canvas.Dot(cx + Mathf.Cos(a) * .014f, cy + Mathf.Sin(a) * .014f, .0105f, C("#de8d73"));
                }
                canvas.Dot(cx, cy, .0075f, C("#f7d88a"));
            }
            return canvas;
        }

        static Paper Marble()
        {
            var a = C("#f2e4d0");
            var b = C("#be8261");
            return new Paper(Size, a).Each((u, v, _) =>
            {
                var x = u * 3;
                var y = v * 3;
                var diamond = Mathf.Abs(Mathf.Repeat(x, 1) - .5f) + Mathf.Abs(Mathf.Repeat(y, 1) - .5f);
                var small = Mathf.Abs(Mathf.Repeat(x + .5f, 1) - .5f) + Mathf.Abs(Mathf.Repeat(y + .5f, 1) - .5f);
                var vein = Mathf.Abs(Noise.Layers(u * 4, v * 4, 81, 3, 4));
                var c = Shade(a, -Soft.Step(.06f, 0, vein) * .14f);
                c = Color.Lerp(c, b, Soft.Step(.15f, .14f, small));
                c = Color.Lerp(c, C("#d2b695"), Soft.Step(.012f, .006f, Mathf.Abs(diamond - .5f)) * .9f);
                return c;
            });
        }

        static Paper Asphalt()
        {
            var canvas = new Paper(Size, C("#707384")).Each((u, v, c) =>
                Shade(c, Noise.Layers(u * 5, v * 5, 51, 4, 5) * .18f));
            var r = Dice(8);
            for (var i = 0; i < 240; i++)
                canvas.Dot(Next(r, 0, 1), Next(r, 0, 1), Next(r, .002f, .005f), r.Next(2) == 0 ? C("#8c90a0") : C("#5a5d6e"), .8f);
            return canvas;
        }

        static Paper Pavement() => new Paper(Size, C("#d9c8b0")).Each((u, v, c) =>
        {
            var row = Mathf.FloorToInt(v * 4);
            var x = Mathf.Repeat(u * 4 + (row % 2) * .5f, 1);
            var y = Mathf.Repeat(v * 4, 1);
            var id = Noise.Value(Mathf.FloorToInt(Mathf.Repeat(u * 4 + (row % 2) * .5f, 4)), row, 5);
            var edge = Mathf.Min(Mathf.Min(x, 1 - x), Mathf.Min(y, 1 - y)) + Noise.Soft(u * 24, v * 24, 3, 24) * .014f;
            c = Shade(c, (id - .5f) * .24f + Noise.Layers(u * 6, v * 6, 13, 3, 6) * .12f);
            c = Shade(c, Soft.Step(.12f, .06f, edge) * .28f);
            return Color.Lerp(c, C("#8c7a69"), Soft.Step(.048f, .024f, edge));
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
            var c = Shade(Color.white, -.06f - id * .24f);
            c = Shade(c, Soft.Step(.6f, .85f, y) * .28f);
            return Color.Lerp(c, new Color(.95f, .88f, .80f), Soft.Step(.13f, .08f, edge) * .85f);
        });

        static Paper Rug()
        {
            var canvas = new Paper(Size, C("#c45c4c")).Each((u, v, _) =>
            {
                var d = Mathf.Max(Mathf.Abs(u - .5f), Mathf.Abs(v - .5f)) * 2;
                var c = d > .9f ? C("#eed5a4") : d > .78f ? C("#3c7476") : d > .74f ? C("#eed5a4") : C("#c45c4c");
                var knit = Mathf.Sin(u * Mathf.PI * 2 * 64) * Mathf.Sin(v * Mathf.PI * 2 * 64);
                return Shade(c, -.05f - knit * .065f);
            });
            for (var k = 4; k > 0; k--)
            {
                var s = k * .075f;
                var c = k % 2 == 0 ? C("#eed5a4") : k == 1 ? C("#e5a93c") : C("#3c7476");
                canvas.Shape(.5f, .5f, s + .02f, (x, y) => (Mathf.Abs(x) + Mathf.Abs(y) - s) * .7f, c);
            }
            return canvas;
        }

        static Paper Straw() => new Paper(Size, C("#e2bc68")).Each((u, v, c) =>
        {
            var x = Mathf.Repeat(u * 14, 1);
            var y = Mathf.Repeat(v * 14, 1);
            var over = (Mathf.FloorToInt(u * 14) + Mathf.FloorToInt(v * 14)) % 2 == 0;
            var across = over ? y : x;
            c = Shade(c, (over ? .12f : -.04f) - Soft.Step(.3f, .5f, Mathf.Abs(across - .5f)) * .32f);
            return c;
        });

        static Paper Glass() => new Paper(Size, C("#9bcfe0")).Each((u, v, c) =>
        {
            c = Color.Lerp(C("#74b2cf"), C("#bfe8ee"), .5f - .5f * Mathf.Cos(v * Mathf.PI * 2));
            var s = Mathf.Repeat(u + v, 1);
            var wide = Soft.Step(.1f, .09f, Mathf.Abs(s - .35f));
            var thin = Soft.Step(.025f, .018f, Mathf.Abs(s - .52f));
            return Color.Lerp(c, Color.white, Mathf.Max(wide, thin) * .45f);
        });

        static Paper Blanket()
        {
            string[] tones = { "#6fa6ae", "#ebbf7d", "#d66b4e", "#6f9f85", "#efe8d0", "#cf94a4" };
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
                return Shade(c, -Soft.Step(.05f, 0, edge) * .32f);
            });
        }
    }
}
