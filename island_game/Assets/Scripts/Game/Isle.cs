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
    /// <summary>The player's island: the land, everything that grows on it, the camp, and clearing it.</summary>
    public sealed class Isle : Stage
    {
        const int RegrowHours = 20;
        public readonly IslandShape shape;
        public readonly List<(Growth growth, Spot spot)> standing = new();
        public readonly Transform plane;
        public readonly Vector3 mooring;
        public readonly Vector3 heading;
        /// <summary>The way into the tent.</summary>
        public readonly Spot tent;
        readonly Transform flame;
        readonly Light fire;

        static SaveData Data => Save.Data;

        /// <param name="usual">Shows the camp as Barnaby left it instead of how the player made it, for the title.</param>
        public Isle(IslandShape shape, bool usual = false) : base("Island")
        {
            this.shape = shape;
            this.usual = usual;
            distance = 14.2f;
            var half = IslandShape.Size * .5f;
            view = Rect.MinMaxRect(-half, -half, half, half);
            field.canStand = shape.CanStand;
            field.floor = shape.Floor;
            steps = p => shape.Planks(p, out _) ? "step_wood" : shape.Beach(p) > .5f ? "step_sand" : "step_grass";
            IslandGround.Build(shape, root);

            var way = shape.DockDirection;
            var end = shape.dock + way * 2.8f;
            Put("dock", end.x, .035f, end.y, Mathf.Atan2(way.x, way.y) * Mathf.Rad2Deg);
            foreach (var b in shape.bridges)
                Put("bridge", b.at.x, shape.BridgeBase(b), b.at.y, Mathf.Atan2(-b.across.y, b.across.x) * Mathf.Rad2Deg);

            var side = new Vector2(-way.y, way.x);
            if (Sea(shape.dock + way * 7 + side * 18) < Sea(shape.dock + way * 7 - side * 18)) side = -side;
            var rest = shape.dock + way * 9.4f + side * 3.4f;
            mooring = new Vector3(rest.x, -.32f, rest.y);
            heading = new Vector3(way.x, 0, way.y);
            plane = Places.Plane(root);
            plane.gameObject.SetActive(false);

            Camp(out flame, out fire);
            tent = Add(shape.camp.x, shape.camp.y - .62f, "do.enter", null, 1.15f, 2.2f);
            tent.door = true;
            if (!usual) Furniture.Ensure(shape);
            furniture = new Furniture(this, false, usual ? Furniture.Usual(shape) : Data.placed)
            {
                ground = p => shape.Coast(p) > .5f && !shape.Planks(p, out _),
            };
            furniture.Show();
            Grow();
            Decorate();
            tick = Tick;
        }

        float Sea(Vector2 p) => -shape.Coast(p);

        void Camp(out Transform flames, out Light light)
        {
            var c = shape.camp;
            var g = shape.Height(c);
            void At(string model, float x, float z, float turn = 0, float scale = 1, float up = 0) =>
                Put(model, c.x + x, shape.Height(c + new Vector2(x, z)) + up, c.y + z, turn, scale);
            const float big = 1.36f;
            Put("tent", c.x, g - .02f, c.y + 1.5f, 0, big);
            Lamp(c.x, g + .9f, c.y - .7f, "#ffb868", 1.1f, 2.6f);
            At("campfire", -2.35f, -1.5f);
            flames = Put("flame", c.x - 2.35f, shape.Height(c + new Vector2(-2.35f, -1.5f)) + .14f, c.y - 1.5f).transform;
            light = Lamp(c.x - 2.35f, g + .8f, c.y - 1.5f, "#ff9a4a", 1.8f, 4.5f);
            At("signpost", 1.75f, -2.55f, 8);
            // Cozy clustered wildflower beds framing the tent flanks and doorstep, like a storybook cottage garden.
            foreach (var (m, x, z, turn, sc) in new[]
            {
                ("flower_c", -1.95f, -.55f, 18f, 1.15f), ("flower_b", -1.45f, -.65f, 74f, 1.05f),
                ("flower_c", -1.05f, -.52f, 140f, 1.0f), ("tuft", -2.35f, -.15f, 30f, 1.1f),
                ("flower_a", 1.25f, -.58f, 40f, 1.15f), ("flower_b", 1.65f, -.68f, 120f, 1.12f),
                ("flower_a", 1.48f, -1.05f, 210f, .95f), ("tuft", 2.25f, -.25f, 95f, 1.15f),
                ("flower_a", 2.38f, -2.65f, 15f, 1.05f), ("flower_b", 1.38f, -2.62f, 160f, .90f),
            })
                Small(m, c + new Vector2(x, z), turn, sc);

            field.Box(c.x, c.y + 1.62f, 2.28f, 2.02f);
            field.Round(c + new Vector2(-2.35f, -1.5f), .5f);
            field.Round(c + new Vector2(1.75f, -2.55f), .1f);
        }

        void Grow()
        {
            var now = DateTimeOffset.UtcNow.ToUnixTimeSeconds();
            Data.gone.RemoveAll(x => x.until < now);
            var gone = new HashSet<int>();
            foreach (var x in Data.gone) gone.Add(x.id);
            var all = Growth.Plant(shape);
            foreach (var p in usual ? new List<Placed>() : Data.placed)
            {
                if (p.inside || !Furniture.Grown(p)) continue;
                var tree = Growth.Planted(p.item == "pine_sapling", p.At);
                planted[tree] = p;
                all.Add(tree);
            }
            foreach (var g in all)
            {
                if (!planted.ContainsKey(g) && furniture.Covers(g.at, g.radius)) continue;
                if (gone.Contains(g.id) && !planted.ContainsKey(g))
                {
                    if (g.kind == GrowthKind.Tree) Put("stump", g.at.x, shape.Height(g.at) - .03f, g.at.y, g.turn, g.scale);
                    continue;
                }
                var made = Put(g.model, g.at.x, shape.Height(g.at) - (g.kind is GrowthKind.Find or GrowthKind.Weed ? 0 : .04f), g.at.y, g.turn, g.scale).transform;
                var stop = g.radius > 0 ? field.Round(g.at, g.radius) : null;
                if (g.kind == GrowthKind.Bush) continue;
                var spot = Add(g.at.x, g.at.y, g.kind switch { GrowthKind.Tree => "do.chop", GrowthKind.Stone => "do.break", GrowthKind.Weed => "do.pull", _ => "do.pick" }, null, g.radius + (g.kind is GrowthKind.Find or GrowthKind.Weed ? .95f : .85f), g.kind == GrowthKind.Tree ? 1.5f : g.kind == GrowthKind.Stone ? 1.25f : .8f);
                if (g.kind != GrowthKind.Find) spot.when = () => Data.chestOpen;
                spot.use = () => g.kind switch
                {
                    GrowthKind.Find => PickUp(g, spot, made),
                    GrowthKind.Weed => Pull(g, spot, made),
                    _ => g.model == "boulder" ? Bounce(g, made) : Clear(g, spot, made, stop),
                };
                standing.Add((g, spot));
            }
        }

        readonly bool usual;
        readonly Dictionary<Growth, Placed> planted = new();

        void Decorate()
        {
            string[] meadowKinds = { "tuft", "tuft", "flower_a", "flower_b", "flower_c", "tuft", "flower_a", "flower_b" };
            var r = new System.Random(shape.seed);
            var half = IslandShape.Size * .5f;
            for (var i = 0; i < 4200; i++)
            {
                var p = new Vector2((float)r.NextDouble() * 2 - 1, (float)r.NextDouble() * 2 - 1) * half;
                var turn = (float)r.NextDouble() * 360;
                var size = .66f + (float)r.NextDouble() * .56f;
                var fresh = shape.Fresh(p);
                if (shape.Coast(p) < 2) continue;
                if (fresh is > .1f and < .75f) { if (i % 2 == 0) Small("reeds", p, turn, size); continue; }
                if (fresh < 1.3f || shape.Beach(p) > .22f) continue;

                var path = shape.Path(p);
                // Keep the central camp yard clear of stray scatter, while dressing the dirt path verges with lush wildflowers!
                if ((p - shape.camp - Vector2.up * .4f).magnitude < 3.6f) continue;
                if (path > .38f) continue;

                // Natural organic flower drifts & richer clustering right along the dirt footpath edge.
                var verge = path is > .06f and <= .38f;
                var drift = Noise.Layers(p.x * .16f, p.y * .16f, shape.seed + 511, 2);
                if (!verge && drift < -.14f && r.NextDouble() < .68) continue;

                string kind;
                if (verge)
                {
                    var pick = r.Next(6);
                    kind = pick < 2 ? "flower_a" : pick < 4 ? "flower_b" : pick == 4 ? "flower_c" : "tuft";
                    size *= .92f;
                }
                else
                {
                    // Group flower species loosely by patch so meadow drifts look natural rather than confetti.
                    var species = Noise.Soft(p.x * .11f, p.y * .11f, shape.seed + 613);
                    if (r.NextDouble() < .34) kind = "tuft";
                    else if (species < -.2f) kind = r.NextDouble() < .7 ? "flower_a" : "flower_c";
                    else if (species > .2f) kind = r.NextDouble() < .7 ? "flower_b" : "flower_a";
                    else kind = meadowKinds[r.Next(meadowKinds.Length)];
                }
                Small(kind, p, turn, size);
            }
        }

        void Small(string model, Vector2 p, float turn, float size) =>
            Put(model, p.x, shape.Height(p) - .01f, p.y, turn, size).GetComponent<Renderer>().shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;

        void Tick(float dt)
        {
            var t = Time.time;
            flame.localScale = new Vector3(1 + Mathf.Sin(t * 9) * .07f, 1 + Mathf.Sin(t * 13) * .13f, 1 + Mathf.Cos(t * 8) * .07f);
            flame.localRotation = Quaternion.Euler(0, t * 30, Mathf.Sin(t * 5) * 4);
            fire.intensity = 1.7f + Mathf.Sin(t * 11) * .2f + Mathf.Sin(t * 17) * .15f;
        }

        void Leave(Growth g, Spot spot)
        {
            spots.Remove(spot);
            standing.RemoveAll(x => x.spot == spot);
            if (planted.TryGetValue(g, out var p)) { furniture.Felled(p); return; }
            Data.gone.Add(new Gone { id = g.id, until = DateTimeOffset.UtcNow.AddHours(RegrowHours).ToUnixTimeSeconds() });
        }

        IEnumerator PickUp(Growth g, Spot spot, Transform made)
        {
            var player = App.It.Player;
            player.Puppet.Play(Act.Grab);
            yield return new WaitForSeconds(.28f);
            Leave(g, spot);
            UnityEngine.Object.Destroy(made.gameObject);
            Get(g.model == "branch" ? "branch" : "shell", 1);
            Data.finds++;
            yield return new WaitForSeconds(.3f);
            player.Puppet.Act = Act.None;
            yield return App.It.Story.Progress();
        }

        /// <summary>Pulls out a weed. It is quick, because there are many.</summary>
        IEnumerator Pull(Growth g, Spot spot, Transform made)
        {
            var player = App.It.Player;
            player.Puppet.Play(Act.Grab);
            var from = made.localPosition;
            for (var t = 0f; t < .24f; t += Time.deltaTime)
            {
                made.localRotation = Quaternion.Euler(Mathf.Sin(t * 70) * 7, g.turn, Mathf.Cos(t * 60) * 7);
                yield return null;
            }
            Leave(g, spot);
            Sound.Play("step_grass", 1.3f, 1.25f);
            Burst.Make("bit_leaf", from + Vector3.up * .15f, 6, 1.6f, .6f, 7, .6f, .12f);
            Burst.Make("bit_puff", from + Vector3.up * .05f, 3, .7f, .4f, .3f, .5f, .1f);
            for (var t = 0f; t < .16f; t += Time.deltaTime)
            {
                made.localPosition = from + Vector3.up * (t * 3.4f);
                made.localScale = Vector3.one * (g.scale * (1 - t * 4));
                yield return null;
            }
            UnityEngine.Object.Destroy(made.gameObject);
            Get("weed", 1);
            player.Puppet.Act = Act.None;
            App.Snap("weed");
        }

        static bool toldOld;

        /// <summary>The old pickaxe is no match for a boulder: it jumps back and the stone stays.</summary>
        IEnumerator Bounce(Growth g, Transform made)
        {
            var player = App.It.Player;
            player.Hold("pickaxe");
            var away = (g.at - player.At).normalized;
            var push = new Vector3(away.x, 0, away.y);
            player.Puppet.Play(Act.Strike);
            Sound.Play("swing", .7f);
            yield return new WaitForSeconds(.31f);
            Sound.Play("strike", 1, 1.35f);
            App.It.Rig.Shake(.2f);
            Burst.Make("bit_stone", made.position + Vector3.up * .55f - push * g.radius, 3, 2.2f, .5f, 8, .6f, .05f);
            player.Puppet.Play(Act.Recoil);
            yield return new WaitForSeconds(.5f);
            player.Puppet.Act = Act.None;
            App.Snap("boulder");
            if (toldOld) Ui.It.Toast("pickaxe", Loc.T("pick.short"));
            else
            {
                toldOld = true;
                yield return App.It.Story.Remark("pick.old")();
            }
        }

        /// <summary>What a tree gives besides wood: saplings from the leafy ones, and above all sap from the pines.</summary>
        IEnumerator Drops(Growth g, Vector3 at)
        {
            var things = new List<(string item, int count)> { ("wood", 3) };
            if (g.model.StartsWith("oak"))
            {
                if (UnityEngine.Random.value < .45f) things.Add(("sapling", 1));
                if (UnityEngine.Random.value < .25f) things.Add(("sap", 1));
            }
            else if (g.model.StartsWith("pine"))
            {
                if (UnityEngine.Random.value < .3f) things.Add(("pine_sapling", 1));
                if (UnityEngine.Random.value < .5f) things.Add(("sap", UnityEngine.Random.value < .3f ? 2 : 1));
            }
            yield return Fly(things, at);
        }

        /// <summary>Things jump out onto the ground and then come to the player.</summary>
        IEnumerator Fly(List<(string item, int count)> things, Vector3 at)
        {
            var player = App.It.Player.transform;
            var all = new List<(Transform thing, Vector3 to, string item, int count)>();
            for (var i = 0; i < things.Count; i++)
            {
                var a = (i + UnityEngine.Random.value * .5f) * Mathf.PI * 2 / things.Count;
                var to = at + new Vector3(Mathf.Cos(a), 0, Mathf.Sin(a)) * .45f;
                to.y = shape.Floor(new Vector2(to.x, to.z)) + .02f;
                var model = things[i].item switch { "wood" => "log", "stone" => "pebble", var x => x };
                all.Add((Library.Spawn(model, root, at, a * 60).transform, to, things[i].item, things[i].count));
            }
            for (var t = 0f; t < .42f; t += Time.deltaTime)
            {
                foreach (var x in all) x.thing.localPosition = Vector3.Lerp(at, x.to, t / .42f) + Vector3.up * (Mathf.Sin(t / .42f * Mathf.PI) * .7f);
                yield return null;
            }
            foreach (var x in all) x.thing.localPosition = x.to;
            if (things.Count > 1) App.Snap("drops");
            yield return new WaitForSeconds(.22f);
            foreach (var x in all)
            {
                for (var t = 0f; t < .16f; t += Time.deltaTime)
                {
                    x.thing.localPosition = Vector3.Lerp(x.to, player.position + Vector3.up * .5f, t / .16f);
                    x.thing.localScale = Vector3.one * (1 - t / .16f * .7f);
                    yield return null;
                }
                UnityEngine.Object.Destroy(x.thing.gameObject);
                Get(x.item, x.count);
            }
        }

        static void Get(string item, int count)
        {
            Data.Give(item, count);
            if (Furniture.Is(item)) Data.ToBar(item, false);
            Sound.Play("pickup");
            Ui.It.Toast(item, "+" + count + "  " + Loc.T("item." + item));
        }

        IEnumerator Clear(Growth g, Spot spot, Transform made, Field.Obstacle stop)
        {
            var player = App.It.Player;
            var tree = g.kind == GrowthKind.Tree;
            const int need = 3;
            player.Hold(tree ? "axe" : "pickaxe");
            var away = (g.at - player.At).normalized;
            var push = new Vector3(away.x, 0, away.y);
            var from = made.localRotation;
            for (var hit = 1; hit <= need; hit++)
            {
                player.Puppet.Play(tree ? Act.Chop : Act.Strike);
                Sound.Play("swing", .7f);
                yield return new WaitForSeconds(.31f);
                Sound.Play(tree ? "chop" : "strike", 1, UnityEngine.Random.Range(.93f, 1.07f));
                App.It.Rig.Shake(.12f);
                var at = made.position + Vector3.up * (tree ? .62f : .4f) - push * g.radius;
                Burst.Make(tree ? "bit_wood" : "bit_stone", at, 6);
                if (tree) Burst.Make("bit_leaf", made.position + Vector3.up * 1.9f, 5, 1.1f, 1.5f, 1.8f, 1, .8f);
                for (var t = 0f; t < .3f; t += Time.deltaTime)
                {
                    var k = Mathf.Sin(t * 42) * Mathf.Exp(-t * 9);
                    if (tree) made.localRotation = Quaternion.AngleAxis(k * 6, Vector3.Cross(Vector3.up, push)) * from;
                    else made.localScale = Vector3.one * g.scale * (1 - Mathf.Abs(k) * .09f);
                    yield return null;
                }
                made.localRotation = from;
            }
            if (stop != null) stop.gone = true;
            Leave(g, spot);
            if (tree) Data.trees++;
            else Data.stones++;
            if (tree)
            {
                Sound.Play("fall");
                Put("stump", g.at.x, shape.Height(g.at) - .03f, g.at.y, g.turn, g.scale);
                made.position += Vector3.up * .22f;
                var over = Vector3.Cross(Vector3.up, push);
                for (var t = 0f; t < .62f; t += Time.deltaTime)
                {
                    made.localRotation = Quaternion.AngleAxis(84 * Mathf.Pow(t / .62f, 2.3f), over) * from;
                    yield return null;
                }
                App.It.Rig.Shake(.3f);
                for (var i = 0; i < 3; i++) Burst.Make("bit_puff", made.position + push * (.6f + i * .8f) + Vector3.up * .3f, 6, 1.3f, .7f, .4f, 1, .4f);
                Burst.Make("bit_leaf", made.position + push * 1.9f + Vector3.up * .7f, 14, 2, 1.3f, 3, 1, .7f);
            }
            else
            {
                Sound.Play("crumble");
                Burst.Make("bit_stone", made.position + Vector3.up * .4f, 14, 3, .8f, 9, 1.5f, .3f);
                Burst.Make("bit_puff", made.position + Vector3.up * .3f, 8, 1.4f, .7f, .4f, 1, .3f);
            }
            var middle = tree ? made.position + push * 1.1f : made.position;
            UnityEngine.Object.Destroy(made.gameObject);
            player.Puppet.Act = Act.None;
            yield return new WaitForSeconds(.12f);
            if (tree) yield return Drops(g, middle + Vector3.up * .3f);
            else yield return Fly(new List<(string, int)> { ("stone", 3) }, middle + Vector3.up * .2f);
            yield return App.It.Story.Progress();
        }
    }
}
