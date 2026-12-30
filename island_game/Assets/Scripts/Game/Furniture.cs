using System;
using System.Collections;
using System.Collections.Generic;
using Heirloom.Art;
using Heirloom.Audio;
using Heirloom.Core;
using Heirloom.UI;
using Heirloom.World;
using UnityEngine;

namespace Heirloom.Game
{
    /// <summary>
    /// What can be picked up and put down again: how it looks, how much room it takes, and where everything stands.
    /// The saved game holds the list. The things themselves are made anew from it after every change.
    /// </summary>
    public sealed class Furniture
    {
        public sealed class Kind
        {
            public string model;
            public float scale = 1, radius, tall;
            public Vector2 half;
            /// <summary>Lies flat, so that you can walk over it.</summary>
            public bool flat;
            /// <summary>Small enough to stand on something else.</summary>
            public bool small;
            /// <summary>Has a top that something small can stand on.</summary>
            public bool table;
            public bool sapling;

            public float Reach => radius > 0 ? radius : half.magnitude;
        }

        public static readonly Dictionary<string, Kind> Kinds = new()
        {
            ["bedroll"] = new() { model = "bedroll", scale = 1.15f, half = new(.52f, 1.06f), tall = .3f },
            ["crate"] = new() { model = "crate", scale = .78f, half = new(.29f, .29f), tall = .55f, table = true },
            ["lantern"] = new() { model = "lantern", scale = 1.15f, radius = .12f, tall = .47f, small = true },
            ["chest"] = new() { model = "chest", scale = 1.25f, half = new(.58f, .38f), tall = .5f },
            ["barrel"] = new() { model = "barrel", radius = .34f, tall = .74f, table = true },
            ["suitcase"] = new() { model = "suitcase", half = new(.35f, .14f), tall = .53f },
            ["seat"] = new() { model = "log", scale = 1.8f, half = new(.46f, .2f), tall = .4f },
            ["rug"] = new() { model = "rug", scale = .82f, half = new(.79f, .84f), tall = .02f, flat = true },
            ["sapling"] = new() { model = "sapling", radius = .16f, tall = .6f, sapling = true },
            ["pine_sapling"] = new() { model = "pine_sapling", radius = .16f, tall = .6f, sapling = true },
        };

        /// <summary>How long a sapling takes to become a tree.</summary>
        const float GrowHours = 20;

        static readonly (string item, float x, float z, float turn)[] InTent =
        {
            ("bedroll", -1.95f, .75f, 0), ("crate", -.98f, 1.62f, 4), ("lantern", -.98f, 1.62f, 30), ("chest", 1.15f, 1.1f, 0),
            ("barrel", 2.2f, 1.55f, 0), ("suitcase", 2.3f, -.35f, 74), ("seat", -2.05f, -1.35f, 0), ("rug", -.82f, -1.05f, 0),
        };

        /// <summary>Seen from the camp.</summary>
        static readonly (string item, float x, float z, float turn)[] AtCamp =
        {
            ("seat", -3.4f, -1.4f, 78), ("barrel", 3.05f, .9f, 0), ("crate", 3.25f, 1.85f, 14),
        };

        public static bool Is(string item) => item != null && Kinds.ContainsKey(item);

        public static List<Placed> Usual(IslandShape shape)
        {
            var all = new List<Placed>();
            foreach (var (item, x, z, turn) in InTent) all.Add(new Placed { item = item, x = x, z = z, turn = turn, inside = true });
            foreach (var (item, x, z, turn) in AtCamp) all.Add(new Placed { item = item, x = shape.camp.x + x, z = shape.camp.y + z, turn = turn });
            return all;
        }

        /// <summary>The first time, everything stands where Barnaby left it.</summary>
        public static void Ensure(IslandShape shape)
        {
            if (Save.Data.furnished) return;
            Save.Data.furnished = true;
            Save.Data.placed = Usual(shape);
        }

        static long Now => DateTimeOffset.UtcNow.ToUnixTimeSeconds();
        static float Age(Placed p) => Mathf.Clamp01((Now - p.since) / (GrowHours * 3600));
        public static bool Grown(Placed p) => Kinds.TryGetValue(p.item, out var k) && k.sapling && Age(p) >= 1;

        /// <summary>Makes one thing with everything that belongs to it.</summary>
        public static GameObject Spawn(string item, Transform parent)
        {
            var kind = Kinds[item];
            var made = Library.Spawn(kind.model, parent, scale: kind.scale);
            if (item == "chest")
            {
                var lid = Library.Spawn("chest_lid", made.transform, new Vector3(0, .36f, .28f));
                if (Save.Data.chestOpen && parent) lid.transform.localRotation = Quaternion.Euler(105, 0, 0);
            }
            return made;
        }

        // What stands in one place.

        readonly Stage stage;
        readonly bool inside;
        readonly List<Placed> list;
        readonly List<GameObject> made = new();
        readonly List<Spot> spots = new();
        readonly List<Field.Obstacle> stops = new();
        /// <summary>Whether something may stand here, apart from what is in the way.</summary>
        public Func<Vector2, bool> ground = _ => true;
        /// <summary>What happens when the closed chest is opened.</summary>
        public Func<IEnumerator> chest;
        public Transform Lid { get; private set; }
        public Spot ChestSpot { get; private set; }

        public Furniture(Stage stage, bool inside, List<Placed> list)
        {
            this.stage = stage;
            this.inside = inside;
            this.list = list;
        }

        /// <summary>How high something stands: on the floor, or on the table under it.</summary>
        float Height(string item, Vector2 at, float turn)
        {
            var kind = Kinds[item];
            if (kind.small && Under(at) is { } table) return stage.field.floor(table.At) + Kinds[table.item].tall;
            var high = stage.field.floor(at);
            if (kind.flat) foreach (var p in Outline(kind, at, turn)) high = Mathf.Max(high, stage.field.floor(p));
            return high + (kind.flat ? inside ? .004f : .03f : 0);
        }

        Placed Under(Vector2 at)
        {
            foreach (var p in list)
                if (p.inside == inside && Kinds.TryGetValue(p.item, out var k) && k.table && (p.At - at).magnitude < k.Reach * .75f) return p;
            return null;
        }

        static IEnumerable<Vector2> Outline(Kind kind, Vector2 at, float turn)
        {
            yield return at;
            if (kind.radius > 0)
            {
                for (var i = 0; i < 8; i++) yield return at + new Vector2(Mathf.Cos(i * Mathf.PI / 4), Mathf.Sin(i * Mathf.PI / 4)) * kind.radius;
                yield break;
            }
            var c = Mathf.Cos(turn * Mathf.Deg2Rad);
            var s = Mathf.Sin(turn * Mathf.Deg2Rad);
            var nx = Mathf.CeilToInt(kind.half.x / .12f);
            var nz = Mathf.CeilToInt(kind.half.y / .12f);
            for (var ix = -nx; ix <= nx; ix++)
            for (var iz = -nz; iz <= nz; iz++)
            {
                var x = kind.half.x * ix / nx;
                var z = kind.half.y * iz / nz;
                yield return at + new Vector2(x * c + z * s, -x * s + z * c);
            }
        }

        /// <summary>Whether there is room for it, away from the player and from the way in and out.</summary>
        public bool Fits(string item, Vector2 at, float turn)
        {
            var kind = Kinds[item];
            if (kind.sapling && inside) return false;
            if (kind.small && Under(at) is { } table)
            {
                foreach (var p in list) if (p != table && p.inside == inside && Kinds.TryGetValue(p.item, out var k) && k.small && (p.At - at).magnitude < .3f) return false;
                return true;
            }
            var low = float.MaxValue;
            var high = float.MinValue;
            foreach (var p in Outline(kind, at, turn))
            {
                if (!stage.field.canStand(p) || !ground(p)) return false;
                if (!kind.flat && !stage.field.Free(p, .03f)) return false;
                if (!kind.flat && App.It && App.It.Player && (p - App.It.Player.At).magnitude < Player.Size) return false;
                var h = stage.field.floor(p);
                low = Mathf.Min(low, h);
                high = Mathf.Max(high, h);
            }
            if (high - low > .22f) return false;
            foreach (var s in stage.spots) if (s.door && (s.at - at).magnitude < kind.Reach + (kind.flat ? 0 : .5f)) return false;
            if (kind.flat) return true;
            // Weeds, shells and flat things are no obstacle to walk over, but nothing is put on top of a plant.
            if (stage is Isle isle) foreach (var (g, _) in isle.standing) if (g.radius <= 0 && (g.at - at).magnitude < kind.Reach + .12f) return false;
            return true;
        }

        /// <summary>Whether something that was put down stands here, so that a tree does not grow back through it.</summary>
        public bool Covers(Vector2 at, float radius)
        {
            foreach (var p in list) if (p.inside == inside && Kinds.TryGetValue(p.item, out var k) && (p.At - at).magnitude < k.Reach + radius + .1f) return true;
            return false;
        }

        public void Show()
        {
            foreach (var m in made) if (m) { if (Application.isPlaying) UnityEngine.Object.Destroy(m); else UnityEngine.Object.DestroyImmediate(m); }
            foreach (var s in spots) stage.spots.Remove(s);
            foreach (var o in stops) stage.field.obstacles.Remove(o);
            made.Clear();
            spots.Clear();
            stops.Clear();
            Lid = null;
            ChestSpot = null;
            // Small things first, so that a lantern is picked up before the crate it stands on.
            foreach (var small in new[] { true, false })
                foreach (var p in list)
                    if (p.inside == inside && Kinds.TryGetValue(p.item, out var kind) && kind.small == small && !Grown(p)) One(p, kind);
        }

        void One(Placed p, Kind kind)
        {
            var thing = Spawn(p.item, stage.root).transform;
            thing.SetLocalPositionAndRotation(new Vector3(p.x, Height(p.item, p.At, p.turn), p.z), Quaternion.Euler(0, p.turn, 0));
            if (kind.sapling) thing.localScale *= 1 + Age(p) * .9f;
            made.Add(thing.gameObject);
            if (p.item == "lantern")
            {
                var light = stage.Lamp(p.x, thing.localPosition.y + .6f, p.z - .1f, "#ffc987", inside ? 1.7f : 1.5f, 4.4f);
                made.Add(light.gameObject);
            }
            if (!kind.flat && !(kind.small && Under(p.At) != null))
                stops.Add(kind.radius > 0 ? stage.field.Round(p.At, kind.radius) : stage.field.Box(p.x, p.z, kind.half.x, kind.half.y, p.turn));

            var spot = stage.Add(p.x, p.z, null, null, (kind.flat ? .5f : kind.radius > 0 ? kind.radius : Mathf.Max(kind.half.x, kind.half.y)) + .72f, thing.localPosition.y - stage.field.floor(p.At) + kind.tall + .6f);
            spots.Add(spot);
            spot.lift = () => Lift(p);
            // Nothing is taken out of the tent before the chest was opened, because the story starts there.
            spot.when = () => spot.lift != null || spot.use != null;
            if (!Save.Data.chestOpen) spot.lift = null;
            switch (p.item)
            {
                case "bedroll":
                    spot.verb = "do.look";
                    spot.use = () => App.It.Story.Remark("tent.bed")();
                    break;
                case "chest":
                    Lid = thing.GetChild(0);
                    ChestSpot = spot;
                    spot.verb = Save.Data.chestOpen ? "do.read" : "do.open";
                    spot.use = Save.Data.chestOpen ? Note : chest;
                    break;
            }
        }

        public static IEnumerator Note() => Ui.It.Letter(Loc.T("note.text"), Loc.T("note.sign"), false);

        IEnumerator Lift(Placed p)
        {
            var player = App.It.Player;
            player.Puppet.Play(Act.Grab);
            yield return new WaitForSeconds(.28f);
            list.Remove(p);
            Burst.Make("bit_puff", stage.On(p.At) + Vector3.up * .1f, 5, 1, .5f, .3f, .7f, .25f);
            Show();
            Save.Data.Give(p.item, 1);
            Save.Data.ToBar(p.item, false);
            Sound.Play("pickup");
            Ui.It.Toast(p.item, Loc.T("item." + p.item));
            yield return new WaitForSeconds(.24f);
            player.Puppet.Act = Act.None;
            App.Snap("lift-" + p.item);
        }

        public IEnumerator Down(string item, Vector2 at, float turn)
        {
            var player = App.It.Player;
            var sapling = Kinds[item].sapling;
            player.Face(at);
            player.Puppet.Play(Act.Grab);
            yield return new WaitForSeconds(.26f);
            var p = new Placed { item = item, x = at.x, z = at.y, turn = turn, inside = inside, since = Now };
            list.Add(p);
            Save.Data.Lose(item);
            Show();
            Sound.Play(sapling ? "step_grass" : "fall", sapling ? 1 : .45f, 1.3f);
            Burst.Make("bit_puff", stage.On(at) + Vector3.up * .06f, 7, 1.2f, .5f, .3f, .7f, .3f);
            // It lands with a little squash.
            var thing = made.Find(m => m && (new Vector2(m.transform.localPosition.x, m.transform.localPosition.z) - at).sqrMagnitude < 1e-4f && m.name == Kinds[item].model);
            var size = thing ? thing.transform.localScale : Vector3.one;
            for (var t = 0f; t < .3f && thing; t += Time.deltaTime)
            {
                var k = Mathf.Sin(t * 24) * Mathf.Exp(-t * 11) * .16f;
                thing.transform.localScale = Vector3.Scale(size, new Vector3(1 + k * .6f, 1 - k, 1 + k * .6f));
                yield return null;
            }
            if (thing) thing.transform.localScale = size;
            player.Puppet.Act = Act.None;
            App.Snap("placed-" + item);
        }

        /// <summary>Takes a planted tree off the list once it is felled.</summary>
        public void Felled(Placed p) => list.Remove(p);

        // What is about to be put down, in front of the player.

        GameObject ghost;
        string ghostItem;
        float ghostTurn;
        static MaterialPropertyBlock paint;
        public Vector2 GhostAt { get; private set; }
        public float GhostTurn => ghostTurn;
        public bool GhostFits { get; private set; }

        public void Ghost(string item)
        {
            if (item != ghostItem || !ghost)
            {
                NoGhost();
                ghost = Spawn(item, stage.root);
                ghostItem = item;
                foreach (var r in ghost.GetComponentsInChildren<Renderer>()) r.shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;
            }
            if (Controls.Turn) { ghostTurn = (ghostTurn + 45) % 360; Sound.Play("hover", 2); }
            var player = App.It.Player;
            var way = player.Forward;
            var kind = Kinds[item];
            // As close as it goes: how far it sticks out to the player depends on how it is turned.
            var side = Quaternion.Euler(0, 0, -ghostTurn);
            var deep = kind.radius > 0 ? kind.radius : Mathf.Abs(Vector2.Dot(side * Vector2.right, way)) * kind.half.x + Mathf.Abs(Vector2.Dot(side * Vector2.up, way)) * kind.half.y;
            var at = player.At + way * (deep + (kind.flat ? .1f : Player.Size + .16f));
            // Something small slides onto the table that is near.
            var best = .55f;
            var on = false;
            if (kind.small)
                foreach (var p in list)
                    if (p.inside == inside && Kinds.TryGetValue(p.item, out var k) && k.table && (p.At - at).magnitude is var far && far < best) { best = far; GhostAt = p.At; on = true; }
            if (!on) GhostAt = new Vector2(Mathf.Round(at.x * 5) / 5, Mathf.Round(at.y * 5) / 5);
            GhostFits = Fits(item, GhostAt, ghostTurn);
            var to = new Vector3(GhostAt.x, Height(item, GhostAt, ghostTurn) + .05f + Mathf.Sin(Time.time * 5) * .025f, GhostAt.y);
            ghost.transform.localPosition = (ghost.transform.localPosition - to).sqrMagnitude > 4 ? to : Vector3.Lerp(ghost.transform.localPosition, to, 1 - Mathf.Exp(-22 * Time.deltaTime));
            ghost.transform.localRotation = Quaternion.Slerp(ghost.transform.localRotation, Quaternion.Euler(0, ghostTurn, 0), 1 - Mathf.Exp(-18 * Time.deltaTime));
            paint ??= new MaterialPropertyBlock();
            var pulse = .5f + .5f * Mathf.Sin(Time.time * 5);
            paint.SetColor("_Glow", GhostFits ? new Color(.1f, .16f, .1f) * (.5f + pulse * .5f) : new Color(.5f, .05f, .04f));
            foreach (var r in ghost.GetComponentsInChildren<Renderer>()) r.SetPropertyBlock(paint);
        }

        public void NoGhost()
        {
            if (ghost) UnityEngine.Object.Destroy(ghost);
            ghost = null;
            ghostItem = null;
        }
    }
}
