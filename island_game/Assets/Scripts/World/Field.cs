using System;
using System.Collections.Generic;
using UnityEngine;

namespace Heirloom.World
{
    /// <summary>Where you can walk. A place says where there is floor, and things in it stand in the way.</summary>
    public sealed class Field
    {
        public sealed class Obstacle
        {
            public Vector2 at;
            public float radius;
            public Vector2 half;
            public float turn;
            public bool gone;
        }

        public Func<Vector2, bool> canStand = _ => true;
        public Func<Vector2, float> floor = _ => 0;
        public readonly List<Obstacle> obstacles = new();

        public Obstacle Round(Vector2 at, float radius)
        {
            var o = new Obstacle { at = at, radius = radius };
            obstacles.Add(o);
            return o;
        }

        public Obstacle Box(float x, float z, float halfX, float halfZ, float turn = 0)
        {
            var o = new Obstacle { at = new Vector2(x, z), half = new Vector2(halfX, halfZ), turn = turn };
            obstacles.Add(o);
            return o;
        }

        public Vector2 Move(Vector2 from, Vector2 by, float radius)
        {
            var steps = Mathf.Max(1, Mathf.CeilToInt(by.magnitude / .08f));
            var step = by / steps;
            var p = from;
            for (var i = 0; i < steps; i++)
            {
                var next = Push(p + step, radius);
                if (Fits(next, step, radius)) { p = next; continue; }
                var x = Push(p + new Vector2(step.x, 0), radius);
                if (Mathf.Abs(step.x) > 1e-5f && Fits(x, new Vector2(step.x, 0), radius)) { p = x; continue; }
                var z = Push(p + new Vector2(0, step.y), radius);
                if (Mathf.Abs(step.y) > 1e-5f && Fits(z, new Vector2(0, step.y), radius)) { p = z; continue; }
                break;
            }
            return p;
        }

        bool Fits(Vector2 p, Vector2 way, float radius) => canStand(p) && canStand(p + way.normalized * radius * .6f);

        public bool Free(Vector2 p, float radius) => canStand(p) && (Push(p, radius) - p).sqrMagnitude < 1e-6f;

        Vector2 Push(Vector2 p, float radius)
        {
            foreach (var o in obstacles)
            {
                if (o.gone) continue;
                if (o.radius > 0)
                {
                    var d = p - o.at;
                    var need = o.radius + radius;
                    if (d.sqrMagnitude >= need * need) continue;
                    p = o.at + (d.sqrMagnitude > 1e-6f ? d.normalized : Vector2.up) * need;
                    continue;
                }
                var c = Mathf.Cos(o.turn * Mathf.Deg2Rad);
                var s = Mathf.Sin(o.turn * Mathf.Deg2Rad);
                var q = p - o.at;
                var local = new Vector2(q.x * c - q.y * s, q.x * s + q.y * c);
                var inner = new Vector2(Mathf.Clamp(local.x, -o.half.x, o.half.x), Mathf.Clamp(local.y, -o.half.y, o.half.y));
                var away = local - inner;
                if (away.sqrMagnitude >= radius * radius) continue;
                if (away.sqrMagnitude > 1e-8f) local = inner + away.normalized * radius;
                else if (o.half.x - Mathf.Abs(local.x) < o.half.y - Mathf.Abs(local.y)) local.x = Mathf.Sign(local.x) * (o.half.x + radius);
                else local.y = Mathf.Sign(local.y) * (o.half.y + radius);
                p = o.at + new Vector2(local.x * c + local.y * s, -local.x * s + local.y * c);
            }
            return p;
        }

        /// <summary>The way around things from one place to another, or as close to it as that, or null when there is none.</summary>
        public List<Vector2> Route(Vector2 from, Vector2 to, float radius, float cell = .4f, int limit = 60000, float close = 0)
        {
            var start = Vector2Int.zero;
            Vector2 Place(Vector2Int c) => from + (Vector2)c * cell;
            var goal = Vector2Int.RoundToInt((to - from) / cell);
            var open = new SortedSet<(float cost, int order, Vector2Int cell)>(Cheapest);
            var came = new Dictionary<Vector2Int, Vector2Int>();
            var spent = new Dictionary<Vector2Int, float> { [start] = 0 };
            var order = 0;
            open.Add((0, 0, start));
            while (open.Count > 0 && spent.Count < limit)
            {
                var top = open.Min;
                open.Remove(top);
                var at = top.cell;
                if (at == goal || (Place(at) - to).magnitude < close)
                {
                    var way = new List<Vector2>();
                    if (at == goal) way.Add(to);
                    else if (at == start) way.Add(from);
                    while (at != start) { way.Add(Place(at)); at = came[at]; }
                    way.Reverse();
                    return way;
                }
                for (var i = 0; i < 8; i++)
                {
                    var d = Around[i];
                    var next = at + d;
                    var cost = spent[at] + (i < 4 ? 1 : 1.414f);
                    if (spent.TryGetValue(next, out var known) && known <= cost) continue;
                    if (next != goal && !Free(Place(next), radius)) continue;
                    spent[next] = cost;
                    came[next] = at;
                    open.Add((cost + ((Vector2)(goal - next)).magnitude, ++order, next));
                }
            }
            return null;
        }

        static readonly Comparer<(float cost, int order, Vector2Int cell)> Cheapest =
            Comparer<(float cost, int order, Vector2Int cell)>.Create((a, b) => a.cost != b.cost ? a.cost.CompareTo(b.cost) : a.order.CompareTo(b.order));

        static readonly Vector2Int[] Around = { new(1, 0), new(-1, 0), new(0, 1), new(0, -1), new(1, 1), new(1, -1), new(-1, 1), new(-1, -1) };
    }
}
