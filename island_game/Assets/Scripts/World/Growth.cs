using System.Collections.Generic;
using Heirloom.Art;
using UnityEngine;

namespace Heirloom.World
{
    public enum GrowthKind { Tree, Stone, Bush, Find, Weed }

    /// <summary>Something that stands on the island: a tree, a stone, a bush, or a thing to pick up.</summary>
    public sealed class Growth
    {
        public int id;
        public GrowthKind kind;
        public string model;
        public Vector2 at;
        public float turn, scale, radius;

        /// <summary>
        /// Decides what stands where. The same shape gives the same list, in the same order, so an id in a saved
        /// game always means the same tree.
        /// </summary>
        public static List<Growth> Plant(IslandShape shape)
        {
            const float cell = 2.75f;
            var made = new List<Growth>();
            var n = Mathf.CeilToInt(IslandShape.Size / cell);
            for (var iz = 0; iz < n; iz++)
            for (var ix = 0; ix < n; ix++)
            {
                var id = iz * n + ix;
                float R(int k) => Noise.Value(id, k, shape.seed + 900);
                var p = new Vector2((ix + .5f + (R(0) - .5f) * .62f) * cell, (iz + .5f + (R(1) - .5f) * .62f) * cell) - Vector2.one * IslandShape.Size * .5f;
                var coast = shape.Coast(p);
                if (coast < 1.1f || shape.Fresh(p) < 1.35f || shape.Path(p) > .02f) continue;
                if ((p - shape.camp).magnitude < 5.4f || (p - shape.dock).magnitude < 3.4f) continue;
                var nearBridge = false;
                foreach (var b in shape.bridges) nearBridge |= (p - b.at).magnitude < 4.6f;
                if (nearBridge) continue;

                var g = new Growth { id = id, at = p, turn = R(2) * 360, scale = .88f + R(3) * .3f };
                var pick = R(4);
                var beach = shape.Beach(p);
                if (beach > .55f)
                {
                    if (pick < .13f && coast > 2.2f) Set(g, GrowthKind.Tree, R(5) < .5f ? "palm_a" : "palm_b", .24f);
                    else if (pick < .27f) Set(g, GrowthKind.Stone, R(5) < .5f ? "rock_a" : "rock_c", .4f);
                    else if (pick < .43f) Set(g, GrowthKind.Find, R(5) < .5f ? "shell_a" : "shell_b", 0);
                    else continue;
                }
                else if (beach > .08f)
                {
                    if (pick < .3f) Set(g, GrowthKind.Bush, R(5) < .5f ? "bush_a" : "bush_b", .36f);
                    else if (pick < .42f) Set(g, GrowthKind.Stone, "rock_a", .4f);
                    else continue;
                }
                else
                {
                    var grove = Noise.Layers(p.x * .045f, p.y * .045f, shape.seed + 300, 2);
                    if (pick < .56f)
                    {
                        var pine = grove > .06f ? .85f : .12f;
                        if (R(5) < pine) Set(g, GrowthKind.Tree, R(6) < .5f ? "pine_a" : "pine_b", .3f);
                        else Set(g, GrowthKind.Tree, R(6) < .4f ? "oak_a" : R(6) < .75f ? "oak_b" : "oak_c", .3f);
                    }
                    else if (pick < .8f) Set(g, GrowthKind.Stone, R(5) < .3f ? "rock_a" : R(5) < .62f ? "rock_b" : R(5) < .82f ? "rock_c" : "boulder", R(5) < .82f ? .46f : .82f);
                    else if (pick < .88f) Set(g, GrowthKind.Bush, R(5) < .5f ? "bush_a" : "bush_b", .38f);
                    else if (pick < .96f) Set(g, GrowthKind.Find, "branch", 0);
                    else continue;
                }
                made.Add(g);
            }
            Weeds(shape, made);
            return made;
        }

        /// <summary>Weeds have ids of their own after all the others, because they came to the island later.</summary>
        static void Weeds(IslandShape shape, List<Growth> made)
        {
            const float cell = 2.1f;
            var others = made.Count;
            var n = Mathf.CeilToInt(IslandShape.Size / cell);
            for (var i = 0; i < n * n; i++)
            {
                float R(int k) => Noise.Value(i, k, shape.seed + 4100);
                var p = new Vector2((i % n + R(0)) * cell, (i / n + R(1)) * cell) - Vector2.one * IslandShape.Size * .5f;
                // They stand in patches, thicker in some places than in others.
                var patch = Noise.Layers(p.x * .09f, p.y * .09f, shape.seed + 700, 2);
                if (R(2) > .37f + patch * .8f) continue;
                if (shape.Coast(p) < 2 || shape.Beach(p) > .15f || shape.Fresh(p) < 1.1f) continue;
                if ((p - shape.camp - Vector2.up * 1.6f).magnitude < 3.3f || (p - shape.dock).magnitude < 3) continue;
                var clear = true;
                foreach (var b in shape.bridges) clear &= (p - b.at).magnitude > 3;
                for (var k = 0; k < others && clear; k++) clear = (made[k].at - p).sqrMagnitude > (made[k].radius + .5f) * (made[k].radius + .5f);
                if (!clear) continue;
                var pick = Mathf.Clamp01(.5f + patch * .9f + (R(3) - .5f) * .9f);
                made.Add(new Growth { id = 100000 + i, kind = GrowthKind.Weed, at = p, turn = R(4) * 360, scale = 1.05f + R(5) * .45f, model = pick < .4f ? "weed_a" : pick < .68f ? "weed_b" : "weed_c" });
            }
        }

        /// <summary>A tree the player planted. It looks a little different in every place.</summary>
        public static Growth Planted(bool pine, Vector2 at)
        {
            var r = Noise.Value(Mathf.RoundToInt(at.x * 10), Mathf.RoundToInt(at.y * 10), 77);
            var g = new Growth { id = -1, at = at, turn = r * 360, scale = .9f + r * .22f };
            Set(g, GrowthKind.Tree, pine ? r < .5f ? "pine_a" : "pine_b" : r < .4f ? "oak_a" : r < .75f ? "oak_b" : "oak_c", .3f);
            return g;
        }

        static void Set(Growth g, GrowthKind kind, string model, float radius)
        {
            g.kind = kind;
            g.model = model;
            g.radius = radius * g.scale;
        }
    }
}
