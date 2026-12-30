using System.Collections.Generic;
using System.Linq;
using Heirloom.Core;
using Heirloom.Game;
using Heirloom.World;
using UnityEditor;
using UnityEngine;

namespace Heirloom.EditorTools
{
    /// <summary>Walks over every island from the dock and says what can't be reached. ./unity.sh Heirloom.EditorTools.Check.Islands</summary>
    public static class Check
    {
        public static void Islands()
        {
            Setup.Ensure();
            var fine = true;
            foreach (var shape in IslandShape.All)
            {
                Save.Fresh();
                Save.Data.shape = shape.id;
                var isle = new Isle(shape);
                const float cell = .25f;
                var start = shape.dock - shape.DockDirection * .9f;
                var seen = new HashSet<Vector2Int> { Vector2Int.zero };
                var todo = new Queue<Vector2Int>(seen);
                var bare = new HashSet<Vector2Int>(seen);
                Vector2 Place(Vector2Int c) => start + (Vector2)c * cell;
                Vector2Int[] ways = { Vector2Int.up, Vector2Int.down, Vector2Int.left, Vector2Int.right };
                while (todo.Count > 0)
                {
                    var at = todo.Dequeue();
                    foreach (var w in ways)
                        if (!seen.Contains(at + w) && isle.field.Free(Place(at + w), Player.Size)) { seen.Add(at + w); todo.Enqueue(at + w); }
                }
                var things = isle.field.obstacles.ToList();
                foreach (var o in things) o.gone = true;
                todo = new Queue<Vector2Int>(bare);
                while (todo.Count > 0)
                {
                    var at = todo.Dequeue();
                    foreach (var w in ways)
                        if (!bare.Contains(at + w) && isle.field.canStand(Place(at + w))) { bare.Add(at + w); todo.Enqueue(at + w); }
                }
                var land = 0;
                var half = Mathf.CeilToInt(IslandShape.Size * .5f / cell);
                for (var x = -half; x <= half; x++) for (var y = -half; y <= half; y++) if (isle.field.canStand(new Vector2(x, y) * cell)) land++;
                bool Near(Vector2 p, float reach)
                {
                    var c = Vector2Int.RoundToInt((p - start) / cell);
                    var r = Mathf.CeilToInt(reach / cell);
                    for (var x = -r; x <= r; x++) for (var y = -r; y <= r; y++)
                        if (seen.Contains(c + new Vector2Int(x, y)) && (Place(c + new Vector2Int(x, y)) - p).magnitude < reach) return true;
                    return false;
                }
                string Count(GrowthKind k) => $"{isle.standing.Count(x => x.growth.kind == k && Near(x.growth.at, x.spot.reach))}/{isle.standing.Count(x => x.growth.kind == k)}";
                var chest = Near(shape.camp + new Vector2(0, -.62f), 1.15f);
                var part = bare.Count / (float)land;
                fine &= chest && part > .97f;
                Debug.Log($"CHECK {shape.id}: chest {(chest ? "ok" : "OUT OF REACH")}, land without trees {part:P1}, trees {Count(GrowthKind.Tree)}, stones {Count(GrowthKind.Stone)}, finds {Count(GrowthKind.Find)}");
                isle.Clear();
            }
            Debug.Log(fine ? "CHECK all islands fine" : "CHECK FAILED");
            EditorApplication.Exit(fine ? 0 : 1);
        }
    }
}
