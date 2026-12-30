using System;
using System.Collections.Generic;
using Heirloom.Art;
using UnityEngine;

namespace Heirloom.World
{
    /// <summary>
    /// The outline of an island with its lakes and rivers. Pure arithmetic: the same shape always gives the same
    /// island, so a saved game only has to remember which one was chosen.
    /// </summary>
    public sealed class IslandShape
    {
        public const float Size = 116;
        public const float Water = 0;

        public sealed class River
        {
            public Vector2[] points;
            public float width;
            /// <summary>Where along the river, from 0 to 1, an old bridge crosses it.</summary>
            public float[] bridges;
        }

        public readonly struct Bridge
        {
            public readonly Vector2 at;
            public readonly Vector2 across;
            public readonly float length;

            public Bridge(Vector2 at, Vector2 across, float length)
            {
                this.at = at;
                this.across = across;
                this.length = length;
            }
        }

        public string id;
        public int seed;
        (Vector2 at, float r)[] land;
        (Vector2 at, float r)[] bays = Array.Empty<(Vector2, float)>();
        (Vector2 at, Vector2 r)[] lakes = Array.Empty<(Vector2, Vector2)>();
        River[] rivers = Array.Empty<River>();
        public Vector2 dock;
        public Vector2 camp;
        public readonly List<Bridge> bridges = new();
        public int LakeCount => lakes.Length;
        public int RiverCount => rivers.Length;

        static Vector2 P(float x, float y) => new(x, y);

        public static readonly IslandShape[] All =
        {
            new IslandShape
            {
                id = "moonbay", seed = 11,
                land = new[] { (P(-24, 4), 21f), (P(24, 4), 21f), (P(0, 20), 24f), (P(-14, 16), 20f), (P(14, 16), 20f) },
                bays = new[] { (P(0, -20), 15f) },
                lakes = new[] { (P(0, 21), P(9, 6)) },
                rivers = new[] { new River { points = new[] { P(-7, 21), P(-18, 24), P(-25, 16), P(-38, 17), P(-56, 13) }, width = 2.3f, bridges = new[] { .42f } } },
                dock = P(20, -22), camp = P(22, -3),
            }.Finish(),
            new IslandShape
            {
                id = "heartwater", seed = 23,
                land = new[] { (P(-15, 13), 22f), (P(15, 13), 22f), (P(0, -4), 22f), (P(0, -17), 15f) },
                bays = new[] { (P(0, 43), 11f) },
                lakes = new[] { (P(0, 9), P(7.5f, 7.5f)) },
                rivers = new[] { new River { points = new[] { P(5, 11), P(16, 15), P(24, 9), P(33, 12), P(52, 9) }, width = 2.2f, bridges = new[] { .38f } } },
                dock = P(0, -35), camp = P(-1, -16),
            }.Finish(),
            new IslandShape
            {
                id = "twinbanks", seed = 37,
                land = new[] { (P(-20, 0), 24f), (P(20, 2), 24f), (P(0, 8), 24f), (P(0, -10), 21f) },
                rivers = new[] { new River { points = new[] { P(4, 58), P(3, 34), P(-6, 20), P(5, 6), P(-4, -8), P(4, -22), P(2, -52) }, width = 2.9f, bridges = new[] { .36f, .62f } } },
                dock = P(26, -26), camp = P(24, -8),
            }.Finish(),
            new IslandShape
            {
                id = "threestreams", seed = 41,
                land = new[] { (P(0, 0), 32f), (P(-20, 17), 17f), (P(22, 14), 17f), (P(3, -23), 17f) },
                lakes = new[] { (P(0, 5), P(8.5f, 7)) },
                rivers = new[]
                {
                    new River { points = new[] { P(-2, 9), P(-6, 20), P(-1, 30), P(-3, 54) }, width = 2.1f, bridges = new[] { .4f } },
                    new River { points = new[] { P(6, 3), P(17, -3), P(27, -2), P(54, -9) }, width = 2.1f, bridges = new[] { .4f } },
                    new River { points = new[] { P(-6, 3), P(-15, -5), P(-25, -5), P(-54, -13) }, width = 2.1f, bridges = new[] { .4f } },
                },
                dock = P(5, -39), camp = P(4, -19),
            }.Finish(),
            new IslandShape
            {
                id = "longtail", seed = 59,
                land = new[] { (P(-33, 11), 17f), (P(-15, 8), 20f), (P(3, 1), 20f), (P(20, -7), 19f), (P(35, -14), 15f) },
                lakes = new[] { (P(-27, 12), P(7.5f, 5)), (P(27, -9), P(5.5f, 4.5f)) },
                rivers = new[] { new River { points = new[] { P(-20, 11), P(-10, 6), P(-3, 13), P(6, 8), P(10, 20), P(12, 50) }, width = 2.1f, bridges = new[] { .22f, .56f } } },
                dock = P(6, -20), camp = P(3, -6),
            }.Finish(),
            new IslandShape
            {
                id = "lagoon", seed = 71,
                land = new[] { (P(-22, -4), 17f), (P(-16, 17), 17f), (P(5, 24), 17f), (P(23, 11), 17f), (P(23, -10), 16f), (P(0, 0), 14f) },
                bays = new[] { (P(1, -14), 13.5f), (P(-1, -34), 13f) },
                lakes = new[] { (P(1, 15), P(6.5f, 5)) },
                rivers = new[] { new River { points = new[] { P(1, 12), P(4, 4), P(1, -8) }, width = 2.1f, bridges = new[] { .55f } } },
                dock = P(26, -24), camp = P(24, -7),
            }.Finish(),
        };

        public static IslandShape Find(string id)
        {
            foreach (var s in All) if (s.id == id) return s;
            return All[0];
        }

        IslandShape Finish()
        {
            foreach (var r in rivers)
            {
                r.points = Curve(r.points);
                foreach (var t in r.bridges)
                {
                    var i = Mathf.Clamp(Mathf.RoundToInt(t * (r.points.Length - 1)), 1, r.points.Length - 2);
                    var along = (r.points[i + 1] - r.points[i - 1]).normalized;
                    bridges.Add(new Bridge(r.points[i], new Vector2(-along.y, along.x), 5.8f));
                }
            }
            var out_ = (dock - camp).normalized;
            var edge = camp;
            for (var i = 0; i < 400 && Coast(edge) > .2f; i++) edge += out_ * .2f;
            dock = edge;
            return this;
        }

        public Vector2 DockDirection => (dock - camp).normalized;

        static Vector2[] Curve(Vector2[] p)
        {
            var made = new List<Vector2>();
            for (var i = 0; i < p.Length - 1; i++)
            {
                var a = p[Mathf.Max(i - 1, 0)];
                var b = p[i];
                var c = p[i + 1];
                var d = p[Mathf.Min(i + 2, p.Length - 1)];
                for (var s = 0; s < 14; s++)
                {
                    var t = s / 14f;
                    made.Add(.5f * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * (t * t) + (3 * b - a - 3 * c + d) * (t * t * t)));
                }
            }
            made.Add(p[^1]);
            return made.ToArray();
        }

        static float Smin(float a, float b, float k)
        {
            var h = Mathf.Max(k - Mathf.Abs(a - b), 0) / k;
            return Mathf.Min(a, b) - h * h * k * .25f;
        }

        /// <summary>How far inland a place is, in metres. Below 0 it is in the sea.</summary>
        public float Coast(Vector2 p)
        {
            var d = 1e6f;
            foreach (var (at, r) in land) d = Smin(d, (p - at).magnitude - r, 14);
            foreach (var (at, r) in bays) d = -Smin(-d, (p - at).magnitude - r, 7);
            d += Noise.Layers(p.x * .085f, p.y * .085f, seed, 3) * 4.6f;
            return -d;
        }

        /// <summary>How far a place is from fresh water, in metres. Below 0 it is in it.</summary>
        public float Fresh(Vector2 p)
        {
            var d = 1e6f;
            foreach (var (at, r) in lakes)
            {
                var q = p - at;
                var a = Mathf.Atan2(q.y, q.x);
                var wobble = 1 + Mathf.Sin(a * 3 + seed) * .07f + Mathf.Sin(a * 5 + seed * 2) * .045f;
                d = Mathf.Min(d, (new Vector2(q.x / r.x, q.y / r.y).magnitude / wobble - 1) * Mathf.Min(r.x, r.y));
            }
            foreach (var r in rivers)
            {
                var near = 1e6f;
                for (var i = 0; i < r.points.Length - 1; i++)
                {
                    var a = r.points[i];
                    var b = r.points[i + 1] - a;
                    var t = Mathf.Clamp01(Vector2.Dot(p - a, b) / Mathf.Max(b.sqrMagnitude, 1e-6f));
                    near = Mathf.Min(near, (p - a - b * t).magnitude);
                }
                d = Smin(d, near - r.width * .5f + Noise.Soft(p.x * .3f, p.y * .3f, seed + 4) * .3f, 2);
            }
            return d;
        }

        public float Height(Vector2 p)
        {
            var coast = Coast(p);
            float h;
            if (coast < 0) h = Mathf.Lerp(0, -3.2f, Mathf.Clamp01(-coast / 9));
            else
            {
                h = Mathf.Lerp(0, .5f, Mathf.Clamp01(coast / 5));
                h += Soft.Step(0, 1, (coast - 4.4f) / 1.7f) * .42f;
                var hills = Mathf.Clamp01((coast - 9) / 8) * Mathf.Clamp01(((p - camp).magnitude - 6) / 8);
                h += Mathf.Max(0, Noise.Layers(p.x * .05f, p.y * .05f, seed + 60, 2) + .1f) * 2.4f * hills;
            }
            var fresh = Fresh(p);
            if (fresh < 3.2f && coast > -4)
            {
                var bed = Mathf.Lerp(-.95f, h, Soft.Step(0, 1, (fresh + .5f) / 1.35f));
                h = Mathf.Min(h, Mathf.Lerp(bed, h, Mathf.Clamp01((fresh - .9f) / 2.3f)));
            }
            return h;
        }

        /// <summary>1 on the beach, 0 on the grass.</summary>
        public float Beach(Vector2 p) => 1 - Soft.Step(0, 1, (Coast(p) - 3.6f) / 2.2f);

        /// <summary>1 on the trodden path from the dock to the camp and on the camp itself.</summary>
        public float Path(Vector2 p)
        {
            var a = dock - DockDirection * 4.5f;
            var b = camp - a;
            var t = Mathf.Clamp01(Vector2.Dot(p - a, b) / b.sqrMagnitude);
            var bend = Mathf.Sin(t * Mathf.PI * 2) * .7f;
            var side = new Vector2(-b.normalized.y, b.normalized.x);
            var road = 1 - Mathf.Clamp01(((p - a - b * t - side * bend).magnitude - .55f) / .9f);
            var yard = 1 - Mathf.Clamp01(((p - camp).magnitude - 3.1f) / 1.4f);
            return Mathf.Max(road, yard);
        }

        /// <summary>The height of the bridge or dock at a place, if there is one.</summary>
        public bool Planks(Vector2 p, out float height)
        {
            foreach (var b in bridges)
            {
                var q = p - b.at;
                var along = Vector2.Dot(q, b.across);
                var side = Mathf.Abs(Vector2.Dot(q, new Vector2(-b.across.y, b.across.x)));
                if (Mathf.Abs(along) > 3.1f || side > .72f) continue;
                var t = along / 2.95f;
                height = BridgeBase(b) + .42f * (1 - t * t) + .045f;
                return true;
            }
            var d = p - dock;
            var out_ = Vector2.Dot(d, DockDirection);
            var off = Mathf.Abs(Vector2.Dot(d, new Vector2(-DockDirection.y, DockDirection.x)));
            height = .5f;
            return out_ is > -1.4f and < 7.05f && off < .82f;
        }

        public float BridgeBase(Bridge b) => Mathf.Max(.45f, Mathf.Min(Height(b.at + b.across * 3.1f), Height(b.at - b.across * 3.1f)) - .02f);

        /// <summary>Whether someone can stand here, apart from trees and stones.</summary>
        public bool CanStand(Vector2 p) => Planks(p, out _) || Height(p) > .03f;

        public float Floor(Vector2 p)
        {
            var h = Height(p);
            return Planks(p, out var planks) ? Mathf.Max(h, planks) : h;
        }

        /// <summary>A little map of the island, as it is shown when choosing one.</summary>
        public Texture2D Map(int size)
        {
            var canvas = new Paper(size, Color.clear).Each((u, v, _) =>
            {
                var p = new Vector2(u - .5f, v - .5f) * Size;
                var coast = Coast(p);
                var fresh = Fresh(p);
                var sea = Color.Lerp(Blob.Hex("#7fd6d6"), Blob.Hex("#4aa9cf"), Mathf.Clamp01(-coast / 12));
                if (coast < 0)
                {
                    var ring = Mathf.Abs(Mathf.Repeat(-coast + Noise.Soft(p.x * .2f, p.y * .2f, 3) * .8f, 4.2f) - 2.1f);
                    var line = Soft.Step(.35f, .1f, ring) * Mathf.Clamp01(1 + coast / 11) * .55f;
                    sea = Color.Lerp(sea, Color.white, line);
                    var fade = Mathf.Clamp01((Size * .5f - p.magnitude) / 3);
                    sea.a = fade;
                    return Color.Lerp(sea, new Color(1, 1, 1, sea.a), Soft.Step(-.7f, -.1f, coast) * .9f);
                }
                if (fresh < 0) return Color.Lerp(Blob.Hex("#6cc7e0"), Blob.Hex("#a7e4ee"), Soft.Step(-.9f, -.2f, fresh));
                var beach = Beach(p);
                if (beach > .5f) return Blob.Hex("#f8e3b0");
                var tone = Noise.Layers(p.x * .05f, p.y * .05f, seed + 60, 2);
                var c = Color.Lerp(Blob.Hex("#86c963"), Blob.Hex("#a9dd78"), Mathf.Clamp01(.4f + tone * 1.4f));
                var (near, _, id) = Noise.Cells(p.x * .3f, p.y * .3f, seed, 64);
                if (id > .32f && fresh > 1.4f && beach < .1f && Path(p) < .1f && near < .3f)
                    c = Color.Lerp(Blob.Hex("#4f9e5c"), Blob.Hex("#6fbb62"), Mathf.Clamp01(.5f + (p.y * .3f - Mathf.Floor(p.y * .3f) - .5f) * 1.6f));
                return Path(p) > .5f ? Blob.Hex("#dcb588") : c;
            });
            foreach (var b in bridges)
            {
                var a = (b.at - b.across * 2.8f) / Size + Vector2.one * .5f;
                var e = (b.at + b.across * 2.8f) / Size + Vector2.one * .5f;
                canvas.Line(a.x, a.y, e.x, e.y, .02f, Blob.Hex("#a8714f"));
            }
            var from = dock / Size + Vector2.one * .5f;
            var to = (dock + DockDirection * 7) / Size + Vector2.one * .5f;
            canvas.Line(from.x, from.y, to.x, to.y, .018f, Blob.Hex("#a8714f"));
            var tent = camp / Size + Vector2.one * .5f;
            canvas.Shape(tent.x, tent.y + .012f, .06f, (x, y) => Mathf.Max(Mathf.Abs(x) * .85f + y * .55f - .02f, -y - .022f), Blob.Hex("#e5614f"));
            return canvas.ToTexture("map-" + id, true);
        }
    }
}
